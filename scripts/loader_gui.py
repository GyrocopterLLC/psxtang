import os
import struct
import sys
from threading import Thread
from typing import Tuple

import numpy as np
import serial
from imgui_bundle import imgui, immapp, implot, portable_file_dialogs
from loguru import logger
from serial.serialutil import SerialException
from serial.tools.list_ports import comports

MAX_CHUNK_SIZE = 512
MIN_CHUNK_SIZE = 16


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
            if param_length < 2048 and (pktlen - framestartpos) > (3 + param_length):
                cmdbyte = int(buf[framestartpos + 3])
                params = buf[(framestartpos + 4) : (framestartpos + 4 + param_length)]
                return (
                    True,
                    cmdbyte,
                    params,
                    framestartpos + 4 + param_length,
                )
    return (False, -1, b"", -1)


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

        self.combo_baud_selected = 3  # 38400

        self.combo_comport_selected = 0
        self.is_connected = False

        self.cpu_in_reset = True
        self.adc_enabled = False

        self.selected_binary_file = os.getcwd()
        self.load_address = "00000000"
        self.load_address_active = False

        self.loader_thread = None
        self.bytes_sent = 0
        self.total_bytes = 0

        self.console_enabled = False
        self.console_buffer = ""
        self.clear_console = False
        self.quit_listener_now = False
        self.listener_thread = None

        self.rx_buf = bytearray()
        self.autoscroll_console = True

        self.temp_plot_data = np.zeros(101)
        self.temp_plot_xs = np.linspace(0, 1, 101)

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

    def reset_cpu(self, hold_reset):
        params = b"\x00" if hold_reset else b"\x01"
        logger.debug("CPU reset asserted" if hold_reset else "CPU reset released")
        self.ser.write(make_serial_packet(0x11, params))

    def enable_adc(self, enabled):
        params = b"\x01" if enabled else b"\x00"
        logger.debug("ADC enabled" if enabled else "ADC disabled")
        self.ser.write(make_serial_packet(0x13, params))

    def create_loader_thread(self):
        # create loader thread and run it
        self.loader_thread = Thread(target=self.load_file)
        self.loader_thread.start()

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

                    self.ser.write(pkt_out)
                    self.bytes_sent += len(nxt_pkt)
            logger.debug("Finished loading file")
        except Exception as e:
            logger.error("Got error in file load! " + str(e))

    def create_com_listener(self):
        self.listener_thread = Thread(target=self.com_listener)
        self.quit_listener_now = False
        self.listener_thread.start()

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
                    pktrx, cmd, params, newpos = decode_serial_packet(
                        bytes(self.rx_buf)
                    )
                    if pktrx:
                        if newpos >= len(self.rx_buf):
                            self.rx_buf.clear()
                        else:
                            self.rx_buf = self.rx_buf[newpos:]
                        logger.debug(
                            f"Got packet: 0x{cmd:02X}: "
                            + ",".join([f"{bb:02X}" for bb in params])
                        )
                        if cmd == 0x93:
                            try:
                                newtemp = float(struct.unpack("<H", params)[0]) / 4.0
                            except Exception as e:
                                logger.warning(
                                    "Could not unpack temperature from packet: "
                                    + str(e)
                                )
                                newtemp = 0
                            self.temp_plot_data = np.hstack(
                                (self.temp_plot_data[1:], np.array([newtemp]))
                            )
            except SerialException as e:
                logger.error("Comport read error! " + str(e))
                break
        logger.debug("listener thread finished")

    def gui(self):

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

        connect_text = "  Connect  " if not self.is_connected else "  Disconnect  "
        if imgui.button(connect_text):
            self.connect()
        imgui.same_line()
        if imgui.button("  Refresh Ports  "):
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

            if imgui.button("Load to Memory"):
                if self.loader_thread is None:
                    self.create_loader_thread()

            if self.loader_thread is not None:
                if self.loader_thread.is_alive():
                    imgui.text("Load progress:")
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
                implot.plot_line("die temp", self.temp_plot_xs, self.temp_plot_data)
                implot.end_plot()
            imgui.end_child()


if __name__ == "__main__":
    logger.remove(0)
    logger.add(sys.stderr, level="INFO")
    mygui = gui()
    immapp.run(
        mygui.gui, window_title="Loader GUI", window_size=(600, 800), with_implot=True
    )

    if mygui.listener_thread is not None and mygui.listener_thread.is_alive():
        mygui.quit_listener_now = True
        mygui.listener_thread.join()
    if mygui.ser.is_open:
        mygui.ser.close()
