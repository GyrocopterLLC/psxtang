import codecs
import os
import struct
import sys
import time
from queue import Queue, Empty
from threading import Lock, Thread
from typing import Tuple

import numpy as np
import serial
from imgui_bundle import imgui, immapp, implot, portable_file_dialogs, hello_imgui
from loguru import logger
from serial.serialutil import SerialException
from serial.tools.list_ports import comports

mono_font = None



def load_fonts():
    global mono_font
    hello_imgui.imgui_default_settings.load_default_font_with_font_awesome_icons()
    mono_font = hello_imgui.load_font("fonts/DroidSansMono.ttf", 15)  # path is relative to assets/

MAX_CHUNK_SIZE = 512
MIN_CHUNK_SIZE = 16
MAX_READ_CHUNK = 1024  # largest read the FPGA answers in one 0x94 reply
MAX_MISMATCHES_SHOWN = 32


def make_serial_packet(cmd: int, params: bytes) -> bytes:
    outbytes = bytearray()
    outbytes.extend(b"\xaa")  # start byte
    outbytes.extend(struct.pack(">H", len(params)))
    outbytes.extend(bytes([cmd]))
    outbytes.extend(params)

    return bytes(outbytes)


def decode_serial_packet(buf: bytes) -> Tuple[bool, int, bytes, int]:
    """
    usage:
        pump in all the bytes currently in your receiver buffer
        if a packet is contained within, the first return value will be
        true, and remaining return values will have useful info
    returns tuple with 4 elements:
        0: true if a packet was decoded. if false, ignore all other values
        1: command byte value
        2: parameters (if any)
        3: position right after last byte of packet (in case there are extra bytes in the buffer)
    """
    framestartpos = buf.find(b"\xaa")
    pktlen = len(buf)
    if framestartpos >= 0:
        # make sure packet is at least 3 more bytes
        if (pktlen - framestartpos) > 3:
            # sanity check on params length
            param_length = struct.unpack(
                ">H", buf[(framestartpos + 1) : (framestartpos + 3)]
            )[0]
            if param_length >= 2048:
                # not a real frame start, skip past it so the buffer can resync
                return (False, -1, b"", framestartpos + 1)
            if (pktlen - framestartpos) > (3 + param_length):
                cmdbyte = int(buf[framestartpos + 3])
                params = buf[(framestartpos + 4) : (framestartpos + 4 + param_length)]
                return (
                    True,
                    cmdbyte,
                    params,
                    framestartpos + 4 + param_length,
                )
    return (False, -1, b"", -1)


CMD_CONSOLE = 0x05     # console bytes inside a frame (uart_link.sv)


def split_link_stream(buf: bytes) -> Tuple[bytes, list, int]:
    """
    Split bytes from the shared loader / console UART (src/uart_link.sv).
    Bytes outside frames, and the payload of 0x05 frames, are AE350 console output; other frames
    are loader replies. returns (console bytes, [(cmd, params)], bytes consumed); an unfinished
    frame at the end is left in the buffer.
    """
    console = bytearray()
    packets = []
    i = 0
    n = len(buf)
    while i < n:
        if buf[i] != 0xAA:
            j = buf.find(b"\xaa", i)
            j = n if j < 0 else j
            console += buf[i:j]
            i = j
            continue
        if n - i < 4:
            break                               # header not complete yet
        param_length = struct.unpack(">H", buf[i + 1:i + 3])[0]
        if param_length >= 2048:
            console.append(buf[i])              # not a real frame start
            i += 1
            continue
        if n - i < 4 + param_length:
            break                               # frame not complete yet
        cmd = buf[i + 3]
        params = bytes(buf[i + 4:i + 4 + param_length])
        if cmd == CMD_CONSOLE:
            console += params
        else:
            packets.append((cmd, params))
        i += 4 + param_length
    return bytes(console), packets, i


class TermEmulator:
    """
    Minimal VT100-ish screen for the serial terminal.
    Completed lines are frozen into a string; only the current (last) line is editable,
    with a cursor column so \\b, \\r and erase sequences overwrite text instead of appending.
    """

    TAB_WIDTH = 8

    def __init__(self):
        self.clear()

    def clear(self):
        self.frozen = ""        # all completed lines, each ending in \n
        self.frozen_bytes = 0   # utf-8 length of frozen (imgui cursor positions are byte offsets)
        self.line = []          # characters of the current line
        self.col = 0            # cursor column in the current line
        self.esc_state = None   # None, "esc" (got ESC), or "csi" (got ESC [)
        self.esc_params = ""

    @property
    def text(self) -> str:
        return self.frozen + "".join(self.line)

    @property
    def cursor_byte_pos(self) -> int:
        return self.frozen_bytes + len("".join(self.line[:self.col]).encode("utf-8"))

    def _put(self, ch: str):
        if self.col < len(self.line):
            self.line[self.col] = ch
        else:
            self.line.extend(" " * (self.col - len(self.line)))
            self.line.append(ch)
        self.col += 1

    def _newline(self):
        done = "".join(self.line).rstrip(" ") + "\n"
        self.frozen += done
        self.frozen_bytes += len(done.encode("utf-8"))
        self.line = []
        self.col = 0

    def _csi(self, final: str):
        params = [int(p) if p.isdigit() else 0 for p in self.esc_params.lstrip("?").split(";")]
        n = params[0]
        if final == "D":    # cursor left
            self.col = max(0, self.col - max(n, 1))
        elif final == "C":  # cursor right
            self.col += max(n, 1)
        elif final == "G":  # cursor to column (1-based)
            self.col = max(n, 1) - 1
        elif final == "K":  # erase in line: 0 = to end, 1 = to start, 2 = whole line
            if n == 0:
                del self.line[self.col:]
            elif n == 1:
                self.line[:self.col + 1] = [" "] * min(self.col + 1, len(self.line))
            elif n == 2:
                self.line = []
        elif final == "P":  # delete characters at cursor
            del self.line[self.col:self.col + max(n, 1)]
        elif final == "@":  # insert blanks at cursor
            self.line[self.col:self.col] = [" "] * max(n, 1)
        elif final == "J" and n in (2, 3):  # clear screen
            self.clear()
        # anything else (colors 'm', cursor up/down, etc.) is ignored

    def feed(self, data: str):
        for ch in data:
            if self.esc_state == "esc":
                self.esc_state = "csi" if ch == "[" else None
                self.esc_params = ""
            elif self.esc_state == "csi":
                if "\x40" <= ch <= "\x7e":
                    self.esc_state = None
                    self._csi(ch)
                else:
                    self.esc_params += ch
            elif ch == "\x1b":
                self.esc_state = "esc"
            elif ch == "\n":
                self._newline()
            elif ch == "\r":
                self.col = 0
            elif ch == "\b":
                self.col = max(0, self.col - 1)
            elif ch == "\t":
                self.col = (self.col // self.TAB_WIDTH + 1) * self.TAB_WIDTH
            elif ch == "\x0c":  # form feed, often used as clear screen
                self.clear()
            elif ch >= " " and ch != "\x7f":
                self._put(ch)
            # other control chars (bell, NUL, ...) are dropped


class gui:
    def __init__(self):
        self.ser = serial.Serial()
        # initial fill
        self.list_ports()
        self.baud_list = [
            "9600",
            "14400",
            "19200",
            "38400",
            "57600",
            "115200",
            "230400",
            "1000000",
            "2000000",
        ]

        self.combo_baud_selected = 8  # 2000000, as top.sv's uart_loader

        self.combo_comport_selected = 0
        self.is_connected = False

        self.cpu_in_reset = True
        self.adc_enabled = False

        self.selected_binary_file = os.getcwd()
        self.load_address = "00000000"
        self.load_address_active = False

        self.loader_thread = None
        self.loader_op = ""
        self.bytes_sent = 0
        self.total_bytes = 0

        # memory read-back
        self.mem_read_queue = Queue()   # 0x94 replies from the listener: (addr, data, timeouts)
        self.read_length = "00000000"   # 0 = length of the selected file
        self.dump_file = ""
        self.verify_result = ""
        self.verify_details = ""

        self.console_enabled = False
        self.console_buffer = ""
        self.clear_console = False
        self.quit_listener_now = False
        self.listener_thread = None

        self.rx_buf = bytearray()
        self.ser_lock = Lock()      # the loader thread and the terminal both write to self.ser
        self.link_decoder = codecs.getincrementaldecoder("utf-8")(errors="replace")
        self.autoscroll_console = True

        self.temp_plot_data = np.zeros((2,101))
        self.temp_plot_xs = np.linspace(0, 1, 101)

        # Terminal variables
        self.term_ser = serial.Serial()
        self.term_combo_baud_selected = 3  # 38400
        self.term_combo_comport_selected = 0
        self.term_is_connected = False
        self.term_console_buffer = ""
        self.term_emu = TermEmulator()
        self.term_clear_console = False
        self.term_quit_listener_now = False
        self.term_listener_thread = None
        self.term_rx_queue = Queue()
        self.term_autoscroll_console = True
        self.term_input_buf = ""
        self.is_terminal_focused = False

    def list_ports(self):
        self.combo_comport_list = []
        for port in comports():
            self.combo_comport_list.append(f"{port.name}, {port.description}")

    def connect(self):
        selected_port = self.combo_comport_list[self.combo_comport_selected].split(",")[
            0
        ]
        selected_baud = int(self.baud_list[self.combo_baud_selected])

        try:
            if self.is_connected:
                logger.debug("disconnecting port")
                self.quit_listener_now = True
                if self.listener_thread is not None and self.listener_thread.is_alive():
                    self.listener_thread.join()
                self.ser.close()
                self.is_connected = False
            else:
                logger.debug(f"connecting to {selected_port} at {selected_baud} baud")
                self.ser = serial.Serial(selected_port, baudrate=selected_baud)
                self.is_connected = True
                logger.debug("success")
                self.create_com_listener()
        except SerialException as e:
            logger.error("Could not connect to comport. " + str(e))

    def term_connect(self):
        selected_port = self.combo_comport_list[self.term_combo_comport_selected].split(",")[
            0
        ]
        selected_baud = int(self.baud_list[self.term_combo_baud_selected])

        try:
            if self.term_is_connected:
                logger.debug("disconnecting port")
                self.term_quit_listener_now = True
                if self.term_listener_thread is not None and self.term_listener_thread.is_alive():
                    self.term_listener_thread.join()
                self.term_ser.close()
                self.term_is_connected = False
            else:
                logger.debug(f"connecting to {selected_port} at {selected_baud} baud")
                self.term_ser = serial.Serial(selected_port, baudrate=selected_baud)
                self.term_is_connected = True
                logger.debug("success")
                self.create_term_com_listener()
        except SerialException as e:
            logger.error("Could not connect to comport. " + str(e))

    def ser_write(self, data: bytes):
        with self.ser_lock:
            self.ser.write(data)

    def reset_cpu(self, hold_reset):
        params = b"\x00" if hold_reset else b"\x01"
        logger.debug("CPU reset asserted" if hold_reset else "CPU reset released")
        self.ser_write(make_serial_packet(0x11, params))

    def enable_adc(self, enabled):
        params = b"\x01" if enabled else b"\x00"
        logger.debug("ADC enabled" if enabled else "ADC disabled")
        self.ser_write(make_serial_packet(0x13, params))

    def create_loader_thread(self, target, label):
        # create loader thread and run it. Loads, reads and verifies share it so they never overlap on the port
        self.loader_op = label
        self.loader_thread = Thread(target=target)
        self.loader_thread.start()

    def read_memory(self, addr: int, length: int) -> Tuple[bytes, int]:
        """
        Read length bytes of DDR memory starting at addr (16-byte aligned) with command 0x14.
        Returns the data (rounded up to 16 bytes) and the number of words the FPGA reported as timed out.
        Progress goes to bytes_sent / total_bytes.
        """
        # drop stale replies
        while not self.mem_read_queue.empty():
            self.mem_read_queue.get_nowait()

        baud = int(self.baud_list[self.combo_baud_selected])
        out = bytearray()
        timeouts = 0
        self.bytes_sent = 0
        self.total_bytes = length
        while len(out) < length:
            chunk = min(MAX_READ_CHUNK, length - len(out))
            chunk = (chunk + MIN_CHUNK_SIZE - 1) // MIN_CHUNK_SIZE * MIN_CHUNK_SIZE
            chunk_addr = addr + len(out)
            self.ser_write(make_serial_packet(0x14, struct.pack("<IH", chunk_addr, chunk)))
            # reply is ~10 bits per byte on the wire, plus up to 0.75 ms per word if the DDR times out
            wait = (chunk + 16) * 10 / baud + chunk / 16 * 0.001 + 1.0
            try:
                rx_addr, data, tmo = self.mem_read_queue.get(timeout=wait)
            except Empty:
                raise TimeoutError(f"no read reply for address 0x{chunk_addr:08X}")
            if rx_addr != chunk_addr or len(data) != chunk:
                raise ValueError(
                    f"read reply mismatch: asked 0x{chunk_addr:08X}+{chunk}, got 0x{rx_addr:08X}+{len(data)}"
                )
            out.extend(data)
            timeouts += tmo
            self.bytes_sent = min(len(out), length)
        return bytes(out), timeouts

    def dump_memory(self):
        try:
            addr = int(self.load_address, 16)
            length = int(self.read_length, 16)
            if length == 0:
                length = os.path.getsize(self.selected_binary_file)
            if addr % MIN_CHUNK_SIZE:
                raise ValueError("read address must be a multiple of 16")
            logger.info(f"Reading {length} bytes from 0x{addr:08X}")
            data, timeouts = self.read_memory(addr, length)
            with open(self.dump_file, "wb") as fil:
                fil.write(data[:length])
            self.verify_result = f"Saved {length} bytes from 0x{addr:08X} to {self.dump_file}"
            if timeouts:
                self.verify_result += f" ({timeouts} words timed out in the FPGA and read as zero)"
            self.verify_details = ""
            logger.info(self.verify_result)
        except Exception as e:
            self.verify_result = "Memory dump failed: " + str(e)
            logger.error(self.verify_result)

    def verify_file(self):
        try:
            addr = int(self.load_address, 16)
            if addr % MIN_CHUNK_SIZE:
                raise ValueError("load address must be a multiple of 16")
            with open(self.selected_binary_file, "rb") as fil:
                expected = fil.read()
            # the loader pads the final write with 0xFF
            fill = (-len(expected)) % MIN_CHUNK_SIZE
            expected = expected + bytes([0xFF] * fill)
            logger.info(f"Verifying {len(expected)} bytes at 0x{addr:08X}")
            data, timeouts = self.read_memory(addr, len(expected))

            exp = np.frombuffer(expected, dtype=np.uint8)
            got = np.frombuffer(data[: len(expected)], dtype=np.uint8)
            bad = np.flatnonzero(exp != got)
            if len(bad) == 0:
                self.verify_result = f"Verify OK: {len(expected)} bytes at 0x{addr:08X} match"
                self.verify_details = ""
            else:
                bad_words = np.unique(bad // MIN_CHUNK_SIZE)
                self.verify_result = (
                    f"Verify FAILED: {len(bad)} bytes differ in {len(bad_words)} of "
                    f"{len(expected) // MIN_CHUNK_SIZE} words, first at 0x{addr + bad[0]:08X}"
                )
                lines = []
                for w in bad_words[:MAX_MISMATCHES_SHOWN]:
                    o = int(w) * MIN_CHUNK_SIZE
                    lines.append(f"0x{addr + o:08X} exp {expected[o:o + 16].hex(' ')}")
                    lines.append(f"{'':10} got {data[o:o + 16].hex(' ')}")
                if len(bad_words) > MAX_MISMATCHES_SHOWN:
                    lines.append(f"... {len(bad_words) - MAX_MISMATCHES_SHOWN} more words")
                self.verify_details = "\n".join(lines)
            if timeouts:
                self.verify_result += f" ({timeouts} words timed out in the FPGA and read as zero)"
            logger.info(self.verify_result)
            if self.verify_details:
                logger.info("\n" + self.verify_details)
        except Exception as e:
            self.verify_result = "Verify failed: " + str(e)
            self.verify_details = ""
            logger.error(self.verify_result)

    def load_file(self):
        try:
            loadaddr = int(self.load_address, 16)
            with open(self.selected_binary_file, "rb") as fil:
                binfile = fil.read()
                logger.debug(f"Loading {len(binfile)} bytes")
                self.bytes_sent = 0
                self.total_bytes = len(binfile)

                while self.bytes_sent < self.total_bytes:
                    bytesremaining = self.total_bytes - self.bytes_sent
                    if bytesremaining > MAX_CHUNK_SIZE:
                        nxt_pkt = binfile[
                            self.bytes_sent : (self.bytes_sent + MAX_CHUNK_SIZE)
                        ]
                    else:
                        nxt_pkt = binfile[
                            self.bytes_sent : (self.bytes_sent + bytesremaining)
                        ]
                    fill_bytes = len(nxt_pkt) % MIN_CHUNK_SIZE

                    if fill_bytes != 0:
                        fill_bytes = MIN_CHUNK_SIZE - fill_bytes
                        nxt_pkt = nxt_pkt + bytes([0xFF] * fill_bytes)
                    pkt_out = b"\xaa" + struct.pack(
                        ">H", len(nxt_pkt) + 4
                    )  # 4 more bytes for address
                    pkt_out = pkt_out + b"\x12"  # command 0x12 = write to RAM
                    pkt_out = pkt_out + struct.pack(
                        "<I", self.bytes_sent + loadaddr
                    )  # bytes sent is the physical address
                    pkt_out = pkt_out + nxt_pkt

                    self.ser_write(pkt_out)
                    self.bytes_sent += len(nxt_pkt)
                    # time.sleep(0.1)
            logger.debug("Finished loading file")
        except Exception as e:
            logger.error("Got error in file load! " + str(e))

    def get_pressed_keys(self):
        keys_pressed = []
        for key in range(imgui.Key.named_key_begin, imgui.Key.named_key_end):
            if imgui.is_key_pressed(imgui.Key(key), repeat=True):
                keys_pressed.append(key)
        return keys_pressed

    def create_com_listener(self):
        self.listener_thread = Thread(target=self.com_listener)
        self.quit_listener_now = False
        self.listener_thread.start()

    def create_term_com_listener(self):
        self.term_listener_thread = Thread(target=self.term_com_listener)
        self.term_quit_listener_now = False
        self.term_listener_thread.start()

    def com_listener(self):
        logger.debug("listener thread started")
        while not self.quit_listener_now:
            if self.clear_console:
                self.clear_console = False
                self.console_buffer = ""
            try:
                if self.ser.in_waiting > 0:
                    newbytes = self.ser.read(self.ser.in_waiting)
                    logger.debug(f"got {len(newbytes)} bytes: {newbytes}")
                    if self.console_enabled:
                        self.console_buffer = (
                            self.console_buffer + ":" + newbytes.hex(":").upper()
                        )
                    self.rx_buf.extend(newbytes)
                    # the AE350 console shares this port: its text goes to the terminal pane
                    console, packets, used = split_link_stream(bytes(self.rx_buf))
                    self.rx_buf = self.rx_buf[used:]
                    if console:
                        self.term_rx_queue.put(self.link_decoder.decode(console))
                    for cmd, params in packets:
                        logger.debug(
                            f"Got packet: 0x{cmd:02X}: "
                            + ",".join([f"{bb:02X}" for bb in params])
                        )
                        if cmd == 0x94:
                            if len(params) >= 5:
                                rd_addr = struct.unpack("<I", params[:4])[0]
                                self.mem_read_queue.put((rd_addr, bytes(params[4:-1]), params[-1]))
                            else:
                                logger.warning("short memory read reply")
                        elif cmd == 0x93:
                            try:
                                int_lrc, int_ulc = struct.unpack("<HH", params)
                                temp_lrc = float(int_lrc) / 4.0
                                temp_ulc = float(int_ulc) / 4.0
                                # newtemp = float(struct.unpack("<H", params)[0]) / 4.0
                            except Exception as e:
                                logger.warning(
                                    "Could not unpack temperature from packet: "
                                    + str(e)
                                )
                                newtemp = 0
                            self.temp_plot_data = np.hstack(
                                (self.temp_plot_data[:,1:], np.array([temp_lrc, temp_ulc])[:,np.newaxis])
                            )
            except SerialException as e:
                logger.error("Comport read error! " + str(e))
                break
        logger.debug("listener thread finished")

    def term_com_listener(self):
        logger.debug("terminal listener thread started")
        # incremental decoder so multi-byte characters split across reads don't raise
        decoder = codecs.getincrementaldecoder("utf-8")(errors="replace")
        while not self.term_quit_listener_now:
            try:
                if self.term_ser.in_waiting > 0:
                    newbytes = self.term_ser.read(self.term_ser.in_waiting)
                    logger.debug(f"terminal got {len(newbytes)} bytes: {newbytes}")
                    self.term_rx_queue.put(decoder.decode(newbytes))
            except SerialException as e:
                logger.error("Terminal comport read error! " + str(e))
                break

        logger.debug("terminal listener thread finished")

    '''
    def term_send_callback(self, data: imgui.InputTextCallbackData) -> int:
        logger.info("callback")
        self.term_input_buf = ""
        # always returns 1, so text is filtered and does not show
        return 1
    '''

    def gui(self):

        imgui.push_style_var(imgui.StyleVar_.child_rounding, 5.0)
        imgui.begin_child("ChildLeft_CPU_Control", imgui.ImVec2(imgui.get_content_region_avail().x * 0.5,
            imgui.get_content_region_avail().y), imgui.ChildFlags_.auto_resize_y | imgui.ChildFlags_.borders)
        # imgui.pop_style_var()
        imgui.push_item_width(-imgui.FLT_MIN)
        combo_clicked, new_sel = imgui.combo(
            "##comports", self.combo_comport_selected, self.combo_comport_list, -1
        )
        if combo_clicked:
            self.combo_comport_selected = new_sel
        combo_clicked, new_sel = imgui.combo(
            "##baudrate", self.combo_baud_selected, self.baud_list, -1
        )
        if combo_clicked:
            self.combo_baud_selected = new_sel
        imgui.pop_item_width()
        connect_text = "Connect" if not self.is_connected else "Disconnect"
        if imgui.button(connect_text, imgui.ImVec2(imgui.get_content_region_avail().x * 0.5, 0)):
            self.connect()
        imgui.same_line()
        if imgui.button("Refresh Ports", imgui.ImVec2(imgui.get_content_region_avail().x, 0)):
            self.list_ports()

        imgui.begin_child(
            "Controls", imgui.ImVec2(0, 0), imgui.ChildFlags_.auto_resize_y
        )
        imgui.separator_text("Controls")
        if self.is_connected:
            clicked, newval = imgui.checkbox("Reset CPU", self.cpu_in_reset)
            if clicked:
                self.cpu_in_reset = newval
                self.reset_cpu(self.cpu_in_reset)

            clicked, newval = imgui.checkbox("Enable ADC logging", self.adc_enabled)
            if clicked:
                self.adc_enabled = newval
                self.enable_adc(self.adc_enabled)
            if imgui.button("Select Binary File"):
                file_dialog = portable_file_dialogs.open_file(
                    "Select a file",
                    default_path=".",
                    filters=["Binary", "*.bin", "All Files", "*"],
                )
                if file_dialog.result():
                    self.selected_binary_file = file_dialog.result()[0]
                    logger.debug(f"Selected binary file: {self.selected_binary_file}")
            imgui.same_line()
            imgui.input_text(
                "##fileselect",
                self.selected_binary_file,
                imgui.InputTextFlags_.read_only,
            )
            imgui.text("Load Address:")
            imgui.same_line()
            scalar_changed, newval = imgui.input_text(
                "hexadecimal",
                self.load_address,
                flags=imgui.InputTextFlags_.chars_hexadecimal
                | imgui.InputTextFlags_.chars_uppercase,
            )
            if scalar_changed:
                self.load_address = newval
                if len(self.load_address) < 8:
                    self.load_address = (
                        "0" * (8 - len(self.load_address)) + self.load_address
                    )
                if len(self.load_address) > 8:
                    self.load_address = self.load_address[0:8]

            if imgui.is_item_active():
                self.load_address_active = True
            else:
                if self.load_address_active:
                    self.load_address_active = False
                    logger.debug(f"new load address! {self.load_address}")

            if imgui.button("Load to Memory") and self.loader_thread is None:
                    self.create_loader_thread(self.load_file, "Load")
            imgui.same_line()
            if imgui.button("Verify Loaded File") and self.loader_thread is None:
                    self.verify_result = ""
                    self.verify_details = ""
                    self.create_loader_thread(self.verify_file, "Verify")

            imgui.text("Read Length:")
            imgui.same_line()
            scalar_changed, newval = imgui.input_text(
                "hex, 0 = file size##readlen",
                self.read_length,
                flags=imgui.InputTextFlags_.chars_hexadecimal
                | imgui.InputTextFlags_.chars_uppercase,
            )
            if scalar_changed:
                self.read_length = newval[-8:].rjust(8, "0")
            if imgui.button("Dump Memory to File") and self.loader_thread is None:
                save_dialog = portable_file_dialogs.save_file(
                    "Save memory dump",
                    default_path="memdump.bin",
                    filters=["Binary", "*.bin", "All Files", "*"],
                )
                if save_dialog.result():
                    self.dump_file = save_dialog.result()
                    self.create_loader_thread(self.dump_memory, "Read")

            if self.verify_result:
                ok = self.verify_result.startswith(("Verify OK", "Saved")) and "timed out" not in self.verify_result
                imgui.text_colored(
                    imgui.ImVec4(0.3, 0.9, 0.3, 1.0) if ok else imgui.ImVec4(1.0, 0.35, 0.35, 1.0),
                    self.verify_result,
                )
                if self.verify_details:
                    imgui.input_text_multiline(
                        "##verify_details",
                        self.verify_details,
                        imgui.ImVec2(-imgui.FLT_MIN, imgui.get_text_line_height() * 10),
                        imgui.InputTextFlags_.read_only,
                    )

            if self.loader_thread is not None:
                if self.loader_thread.is_alive():
                    imgui.text(f"{self.loader_op} progress:")
                    imgui.same_line()
                    if self.total_bytes != 0:
                        imgui.progress_bar(
                            self.bytes_sent / self.total_bytes, imgui.ImVec2(0, 0)
                        )
                else:
                    self.loader_thread = None
        imgui.end_child()

        if self.is_connected:
            imgui.separator_text("Console Output")
            clicked, newval = imgui.checkbox("Show Console Log", self.console_enabled)
            if clicked:
                self.console_enabled = newval

            if self.console_enabled:
                imgui.begin_child(
                    "Console", imgui.ImVec2(0, 200), imgui.ChildFlags_.borders
                )

                imgui.push_text_wrap_pos(400)
                imgui.text_unformatted(self.console_buffer)
                if self.autoscroll_console:
                    imgui.set_scroll_here_y(1.0)
                imgui.pop_text_wrap_pos()
                imgui.end_child()

                clicked, newval = imgui.checkbox(
                    "Autoscroll Console", self.autoscroll_console
                )
                if clicked:
                    self.autoscroll_console = newval

                imgui.same_line()
                if imgui.button("  Clear Console  "):
                    self.clear_console = True

            imgui.begin_child(
                "Temperature Plot", imgui.ImVec2(0, 400), imgui.ChildFlags_.borders
            )
            if implot.begin_plot("Temperature"):
                implot.setup_axes("", "Temp (degC)", implot.AxisFlags_.no_tick_labels)
                implot.setup_axes_limits(0, 1, 0, 100)
                implot.plot_line("die temp (LR)", self.temp_plot_xs, self.temp_plot_data[0,:])
                implot.plot_line("die temp (UL)", self.temp_plot_xs, self.temp_plot_data[1,:])
                implot.end_plot()
            imgui.end_child()
        imgui.end_child()

        imgui.same_line()

        # imgui.push_style_var(imgui.StyleVar_.child_rounding, 5.0)
        imgui.begin_child("ChildRight_SerialTerminal", imgui.ImVec2(imgui.get_content_region_avail().x,
            imgui.get_content_region_avail().y), imgui.ChildFlags_.auto_resize_y | imgui.ChildFlags_.borders)

        imgui.push_item_width(-imgui.FLT_MIN)
        combo_clicked, new_sel = imgui.combo(
            "##term_comports", self.term_combo_comport_selected, self.combo_comport_list, -1
        )
        if combo_clicked:
            self.term_combo_comport_selected = new_sel
        combo_clicked, new_sel = imgui.combo(
            "##term_baudrate", self.term_combo_baud_selected, self.baud_list, -1
        )
        if combo_clicked:
            self.term_combo_baud_selected = new_sel

        imgui.pop_item_width()
        connect_text = "Connect" if not self.term_is_connected else "Disconnect"
        if imgui.button(connect_text+"##term", imgui.ImVec2(imgui.get_content_region_avail().x * 0.5, 0)):
            # logger.info("trying to connect terminal")
            self.term_connect()
        imgui.same_line()
        if imgui.button("Refresh Ports##term", imgui.ImVec2(imgui.get_content_region_avail().x, 0)):
            self.list_ports()

        imgui.separator_text("Terminal")

        # the console comes over the loader port too (uart_link), so either connection shows it
        if self.term_is_connected or self.is_connected:

            temp_focused = self.is_terminal_focused

            if temp_focused:
                imgui.push_style_color(imgui.Col_.border, imgui.ImVec4(.9, .25, .85, 1.0))
                imgui.push_style_var(imgui.StyleVar_.window_border_size, 1.0)
            # imgui.begin_child(
            #     "Terminal", imgui.ImVec2(0, 600), imgui.ChildFlags_.borders
            # )
            self.is_terminal_focused = imgui.is_window_focused(imgui.FocusedFlags_.child_windows)
            # imgui.push_text_wrap_pos(400)
            # imgui.text_unformatted(self.term_console_buffer)

            # Receive from queue, inform scroll if we have new data
            if self.term_clear_console:
                self.term_clear_console = False
                self.term_emu.clear()
                self.term_console_buffer = ""
            more_queue = True
            new_data_rcvd = False
            while more_queue:
               try:
                   rxchars = self.term_rx_queue.get(block=False)
                   new_data_rcvd = True
                   self.term_emu.feed(rxchars)
               except Empty:
                   more_queue = False
            if new_data_rcvd:
                self.term_console_buffer = self.term_emu.text

            # Grab typed characters before the multiline widget runs; it empties the queue even when read only
            typed_chars = list(imgui.get_io().input_queue_characters)
            keyspressed = self.get_pressed_keys()

            # figure out the trailing button height
            frame_height = imgui.get_frame_height_with_spacing()

            imgui.input_text_multiline("##terminal_window", self.term_console_buffer,
                imgui.ImVec2(-imgui.FLT_MIN, imgui.get_content_region_avail().y - frame_height),
                imgui.InputTextFlags_.read_only | imgui.InputTextFlags_.callback_always | imgui.InputTextFlags_.allow_tab_input,
                self.set_cursor_callback)
            # only type into the terminal while the multiline box itself is active (not the input box below it)
            if imgui.is_item_active():
                output_bytes = self.convert_keys_to_serial(keyspressed, typed_chars)
                if output_bytes:
                    if self.term_ser.is_open:
                        self.term_ser.write(output_bytes)
                    elif self.is_connected:
                        # console input frame: any byte value gets through to the AE350
                        self.ser_write(make_serial_packet(CMD_CONSOLE, output_bytes))
                    logger.debug(f"terminal keys: {output_bytes!r}")
            imgui.begin_child("##terminal_window")


            scrollY = imgui.get_scroll_y()
            scrollMaxY = imgui.get_scroll_max_y()

            if new_data_rcvd:
                if self.term_autoscroll_console:
                # if True:
                    # imgui.set_scroll_y(imgui.get_scroll_max_y())
                    imgui.set_scroll_here_y(1.0)
            else:
                self.term_autoscroll_console = imgui.get_scroll_y() >= imgui.get_scroll_max_y()


            self.last_term_length = len(self.term_console_buffer)

            # imgui.text("Keys pressed:")
            # for k in keyspressed:
            #     imgui.same_line()
            #     imgui.text(f"{imgui.get_key_name(k)} ({k})")

            # if self.term_autoscroll_console:
                # imgui.set_scroll_here_y(1.0)
            # imgui.pop_text_wrap_pos()
            imgui.end_child()
            if temp_focused:
                imgui.pop_style_color()
                imgui.pop_style_var()

            # clicked, newval = imgui.checkbox(
                # "Autoscroll Console##term", self.term_autoscroll_console
            # )
            # if clicked:
                # self.term_autoscroll_console = newval
            # if self.term_autoscroll_console:
            #     imgui.text("Autoscroll here:")
            # else:
            #     imgui.text("Type here:")
            # imgui.same_line()
            # imgui.set_next_item_width(-imgui.FLT_MIN)
            # textflags = imgui.InputTextFlags_.enter_returns_true
            # changed, textval = imgui.input_text("##terminput","", textflags)
            # if changed:
            #     imgui.set_keyboard_focus_here(-1)
            #     if self.term_ser.is_open:
            #         self.term_ser.write(textval.encode() + b'\x0D')
            #         logger.debug('terminal sent: '+textval)
            #     else:
            #         logger.debug('pressed enter: '+textval)

            if imgui.button("  Clear Console  "):
                self.term_clear_console = True
    #
    #         imgui.same_line()
    #         imgui.text(f"ScrollY: {scrollY}")
    #         imgui.same_line()
    #         imgui.text(f"ScrollMaxY: {scrollMaxY}")
        imgui.end_child()
        imgui.pop_style_var()

    # VT100/xterm sequences for non-printing keys: (CSI final char) or (CSI number ~)
    TERM_CSI_KEYS = {
        imgui.Key.up_arrow: "A", imgui.Key.down_arrow: "B",
        imgui.Key.right_arrow: "C", imgui.Key.left_arrow: "D",
        imgui.Key.home: "H", imgui.Key.end: "F",
    }
    TERM_TILDE_KEYS = {
        imgui.Key.insert: 2, imgui.Key.delete: 3,
        imgui.Key.page_up: 5, imgui.Key.page_down: 6,
        imgui.Key.f5: 15, imgui.Key.f6: 17, imgui.Key.f7: 18, imgui.Key.f8: 19,
        imgui.Key.f9: 20, imgui.Key.f10: 21, imgui.Key.f11: 23, imgui.Key.f12: 24,
    }
    TERM_SS3_KEYS = {imgui.Key.f1: "P", imgui.Key.f2: "Q", imgui.Key.f3: "R", imgui.Key.f4: "S"}
    # Ctrl + punctuation control codes (Ctrl+letter is handled arithmetically)
    TERM_CTRL_KEYS = {
        imgui.Key.space: 0x00, imgui.Key._2: 0x00,
        imgui.Key.left_bracket: 0x1B, imgui.Key.backslash: 0x1C, imgui.Key.right_bracket: 0x1D,
        imgui.Key._6: 0x1E, imgui.Key.minus: 0x1F,
    }
    # TERM_BACKSPACE = b"\x7f"  # change to b"\x08" if the target expects ^H
    TERM_BACKSPACE = b"\x08"

    def convert_keys_to_serial(self, keys_pressed, typed_chars) -> bytes:
        """Convert this frame's pressed keys and typed characters into bytes for the serial terminal.

        Printable text comes from typed_chars (already shifted / keyboard-layout aware).
        Control keys, Ctrl/Alt combos, arrows, function keys etc. come from keys_pressed.
        """
        io = imgui.get_io()
        ctrl, shift, alt = io.key_ctrl, io.key_shift, io.key_alt
        altgr = ctrl and alt  # AltGr shows up as Ctrl+Alt on Windows; its characters arrive in typed_chars
        # xterm modifier parameter: 1 + shift + 2*alt + 4*ctrl
        mod_param = 1 + (1 if shift else 0) + (2 if alt else 0) + (4 if ctrl else 0)

        out = bytearray()

        # Printable characters (the backend does not queue chars for Ctrl+key or Alt+key)
        for c in typed_chars:
            if c >= 0x20 and c != 0x7F:
                out += chr(c).encode("utf-8")

        for k in keys_pressed:
            key = imgui.Key(k)

            if key in (imgui.Key.enter, imgui.Key.keypad_enter):
                out += b"\r"
            elif key == imgui.Key.backspace:
                out += self.TERM_BACKSPACE
            elif key == imgui.Key.tab:
                out += b"\x1b[Z" if shift else b"\t"
            elif key == imgui.Key.escape:
                out += b"\x1b"
            elif key in self.TERM_CSI_KEYS:
                final = self.TERM_CSI_KEYS[key]
                out += (f"\x1b[1;{mod_param}{final}" if mod_param > 1 else f"\x1b[{final}").encode()
            elif key in self.TERM_TILDE_KEYS:
                num = self.TERM_TILDE_KEYS[key]
                out += (f"\x1b[{num};{mod_param}~" if mod_param > 1 else f"\x1b[{num}~").encode()
            elif key in self.TERM_SS3_KEYS:
                final = self.TERM_SS3_KEYS[key]
                out += (f"\x1b[1;{mod_param}{final}" if mod_param > 1 else f"\x1bO{final}").encode()
            elif imgui.Key.a <= key <= imgui.Key.z and not altgr:
                idx = int(key) - int(imgui.Key.a)
                if ctrl:
                    # Ctrl+A..Z -> 0x01..0x1A
                    out += b"\x1b" if alt else b""
                    out.append(idx + 1)
                elif alt:
                    # Alt+letter -> ESC prefix (xterm "meta sends escape")
                    out += b"\x1b" + chr((ord("A") if shift else ord("a")) + idx).encode()
            elif ctrl and not altgr and key in self.TERM_CTRL_KEYS:
                out.append(self.TERM_CTRL_KEYS[key])

        return bytes(out)

    def set_cursor_callback(self, callback_data: imgui.InputTextCallbackData) -> int:
        # put the caret where the remote device's cursor is
        target_cursor_pos = self.term_emu.cursor_byte_pos
        if target_cursor_pos >= 0:
            callback_data.cursor_pos = target_cursor_pos

            callback_data.selection_start = target_cursor_pos
            callback_data.selection_end = target_cursor_pos

        return 0

if __name__ == "__main__":
    logger.remove(0)
    logger.add(sys.stderr, level="INFO")
    mygui = gui()
    params = hello_imgui.RunnerParams()
    params.callbacks.load_additional_fonts = load_fonts
    params.callbacks.show_gui = mygui.gui
    # immapp.run(params)
    immapp.run(
        mygui.gui, window_title="Loader GUI", window_size=(1000, 1000), with_implot=True
    )

    if mygui.listener_thread is not None and mygui.listener_thread.is_alive():
        mygui.quit_listener_now = True
        mygui.listener_thread.join()
    if mygui.ser.is_open:
        mygui.ser.close()

    if mygui.term_listener_thread is not None and mygui.term_listener_thread.is_alive():
        mygui.term_quit_listener_now = True
        mygui.term_listener_thread.join()
    if mygui.term_ser.is_open:
        mygui.term_ser.close()
