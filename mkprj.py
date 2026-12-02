# creates a Gowin project tcl script for psxtang
#
import datetime
import re
import subprocess
from pathlib import Path
from queue import Empty, Queue
from random import getrandbits
from threading import Thread

from rich.progress import BarColumn, Progress, TaskProgressColumn, TextColumn

### repeat runs
num_random_iterations = 16
num_simultaneous_threads = 4

### main project options
gw_ide_cmd = r"C:\Gowin\Gowin_V1.9.12.02_x64\IDE\bin\gw_sh.exe"
project_folder_prefix = "sizeroundedpipelined_"
output_name = "psxtang"
device_name = "GW5AST-LV138PG484AC1/I0"
device_version = "C"
verilog_version = "sysv2017"
vhdl_version = "vhd2019"
convert_ram32_to_ram16 = False
correct_hold_violation = True
replicate_resources = False
clock_route = False
use_dedicated_io = ["sspi", "cpu"]
top_module = "top"
generate_text_timing_report = True
place_options = [
    1,
]
route_options = [
    2,
]

### source file lists
srcs_verilog = [
    "src/Gowin_PLL_AE350/Gowin_PLL_AE350.v",
    "src/Gowin_PLL_AE350/Gowin_PLL_AE350_mod.v",
    "src/Gowin_PLL_DDR3/Gowin_PLL_DDR3_350.v",
    "src/Gowin_PLL_DDR3/Gowin_PLL_DDR3_350_mod.v",
    "src/Gowin_PLL_HDMI/pll_27.v",
    "src/Gowin_PLL_HDMI/pll_27_mod.v",
    "src/Gowin_PLL_HDMI/pll_hdmi.v",
    "src/Gowin_PLL_HDMI/pll_hdmi_mod.v",
    "src/Gowin_PLL_PSX/Gowin_PLL_PSX.v",
    "src/Gowin_PLL_PSX/Gowin_PLL_PSX_mod.v",
    "src/Gowin_PLL_PSX/pll_clkvid.v",
    "src/Gowin_PLL_PSX/pll_clkvid_mod.v",
    # "src/Sine_1kHz_16b_32ksps.sv",
    "src/adc_control.sv",
    "src/ahb2wb_pipelined.sv",
    "src/apb2sdram.sv",
    "src/apb_psx_control.sv",
    "src/cdc_fifo_ssram.sv",
    "src/cdc_pulse.sv",
    "src/ddr3/DDR3_TOP.v",
    # "src/ddr3/DDR3_define.v",
    "src/ddr3/ahb_to_mem.sv",
    "src/ddr3/ddr3_1_4code_hs.dec.v",
    # "src/ddr3/ddr3_name.v",
    # "src/ddr3/gwmc_local_param.v",
    # "src/ddr3/gwmc_param.v",
    "src/ddr_arbiter/ddr_arbiter.sv",
    "src/ddr_arbiter/fifo_sc_ssram.sv",
    "src/frame_buffer/fb_mem_control.sv",
    "src/frame_buffer/fb_read_control.sv",
    "src/frame_buffer/fb_top.sv",
    "src/frame_buffer/fb_write_control.sv",
    "src/gowin_adc/gowin_adc_lrc.v",
    "src/hdmi/audio_clock_regeneration_packet.sv",
    "src/hdmi/audio_info_frame.sv",
    "src/hdmi/audio_sample_packet.sv",
    "src/hdmi/auxiliary_video_information_info_frame.sv",
    "src/hdmi/fb_to_hdmi.sv",
    "src/hdmi/packet_assembler.sv",
    "src/hdmi/packet_picker.sv",
    "src/hdmi/serializer.sv",
    "src/hdmi/source_product_description_info_frame.sv",
    "src/hdmi/tmds_channel.sv",
    "src/pll_init.v",
    "src/psx_top.sv",
    # "src/riscv_ae350/gw_dtcm.dec.v",
    # "src/riscv_ae350/gw_dtcm_config.v",
    # "src/riscv_ae350/gw_itcm.dec.v",
    # "src/riscv_ae350/gw_itcm_config.v",
    # "src/riscv_ae350/riscv_ae350_config.v",
    # "src/riscv_ae350/riscv_ae350_ddr3.dec.v",
    # "src/riscv_ae350/riscv_ae350_flash.dec.v",
    "src/riscv_ae350/riscv_ae350_soc.dec.v",
    "src/riscv_ae350/riscv_ae350_top.v",
    "src/savestates_stub.sv",
    "src/sdram.sv",
    "src/sdspi/sdckgen.v",
    "src/sdspi/sdcmd.v",
    "src/sdspi/sdfrontend.v",
    "src/sdspi/sdio.v",
    "src/sdspi/sdio_top.v",
    "src/sdspi/sdrxframe.v",
    "src/sdspi/sdtxframe.v",
    "src/sdspi/sdwb.v",
    "src/top.sv",
    # "src/randomizer_top.v",
    "src/uart_fixed.sv",
    # "src/uart_loader.sv",
    "src/uart_loader_adc.sv",
]

srcs_vhdl = [
    # "src/gowin_multalu/gowin_multalu_gte.vhd",
    "src/psx/cpu.vhd",
    # "src/psx/cpu_calcResult_dsp.vhd",
    "src/psx/datacache.vhd",
    "src/psx/divider.vhd",
    "src/psx/dma.vhd",
    "src/psx/dpram_mdec_12x64.vhd",
    "src/psx/dpram_same.vhd",
    "src/psx/export.vhd",
    "src/psx/gpu/divider.vhd",
    "src/psx/gpu/dpram_dif.vhd",
    "src/psx/gpu/gpu.vhd",
    # "src/psx/gpu/gpu_vramsizerounded_pipelined.vhd",
    "src/psx/gpu/gpu_cpu2vram.vhd",
    "src/psx/gpu/gpu_crosshair.vhd",
    "src/psx/gpu/gpu_dither.vhd",
    "src/psx/gpu/gpu_fillVram.vhd",
    "src/psx/gpu/gpu_line.vhd",
    "src/psx/gpu/gpu_overlay.vhd",
    "src/psx/gpu/gpu_pixelpipeline.vhd",
    "src/psx/gpu/gpu_poly.vhd",
    "src/psx/gpu/gpu_rect.vhd",
    "src/psx/gpu/gpu_reqVRAMwrap_dsp.vhd",
    "src/psx/gpu/gpu_videoout.vhd",
    "src/psx/gpu/gpu_videoout_async.vhd",
    "src/psx/gpu/gpu_videoout_sync.vhd",
    "src/psx/gpu/gpu_vram2cpu.vhd",
    "src/psx/gpu/gpu_vram2vram.vhd",
    "src/psx/gpu/justifier_sensor.vhd",
    "src/psx/gpu/mul32u.vhd",
    "src/psx/gpu/mul9s.vhd",
    "src/psx/gpu/pGPU.vhd",
    "src/psx/gte/gte_UNRDivide.vhd",
    "src/psx/gte/gte_dup_mac.vhd",
    "src/psx/gte/gte_mac0.vhd",
    # "src/psx/gte/gte_mac123_dsp.vhd",
    "src/psx/gte/gte_mac123_dsp_shifta.vhd",
    "src/psx/gte/pGTE.vhd",
    "src/psx/irq.vhd",
    "src/psx/mdec.vhd",
    "src/psx/memctrl.vhd",
    "src/psx/memorymux.vhd",
    "src/psx/psx_ddr_adapter_cdc.vhd",
    # "src/psx/savestates.vhd",
    "src/psx/spu/spu.vhd",
    "src/psx/spu/spu_gauss.vhd",
    "src/psx/spu/spu_ram.vhd",
    "src/psx/timer.vhd",
    # "src/simple_gpio.vhd",
]

# files that need to be inserted into library "mem"
srcs_vhdl_mem = [
    "src/cdc_fifo.vhd",
    "src/psx/dpram_dif.vhd",
    "src/psx/RamMLAB.vhd",
    "src/psx/SyncFifo.vhd",
    "src/psx/SyncFifoFallThrough.vhd",
    "src/psx/SyncFifoFallThroughMLAB.vhd",
    "src/psx/spu/spram.vhd",
]
src_phys_constraints = "src/mem_load_testing.cst"
src_clk_constraints = "src/mem_load_testing.sdc"

# include directories
include_dirs = ["src", "src/ddr3", "src/riscv_ae350"]


def make_tcl_file(project_folder: str, place_option: int, route_option: int):

    with open(f"{project_folder}/proj.tcl", "w+") as tclfile:
        tclfile.write("# Auto-generated project file\n")
        tclfile.write(
            "# Created " + datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S") + "\n"
        )

        tclfile.write("\n")
        tclfile.write("# Main options #\n")
        tclfile.write(f"set_device {device_name} -device_version {device_version}\n")
        tclfile.write("set_option -synthesis_tool gowinsynthesis\n")
        tclfile.write(f"set_option -output_base_name {output_name}\n")
        tclfile.write(f"set_option -top_module {top_module}\n")
        tclfile.write(f"set_option -verilog_std {verilog_version}\n")
        tclfile.write(f"set_option -vhdl_std {vhdl_version}\n")
        if not convert_ram32_to_ram16:
            # no need for true option, its the default
            tclfile.write("set_option -convert_sdp32_36_to_sdp16_18 0\n")
        if generate_text_timing_report:
            tclfile.write("set_option -gen_text_timing_rpt 1\n")
        # i don't even wanna know what timing will look like if this next one is 0
        # but supposedly the default is 1, so this next line might be unnecessary
        tclfile.write("set_option -timing_driven 1\n")
        # maybe play with these next three options to see if any improvements
        if correct_hold_violation:
            tclfile.write("set_option -correct_hold_violation 1\n")
        else:
            tclfile.write("set_option -correct_hold_violation 0\n")
        if clock_route:
            tclfile.write("set_option -clock_route_order 1\n")
        else:
            tclfile.write("set_option -clock_route_order 0\n")
        if replicate_resources:
            tclfile.write("set_option -replicate_resources 1\n")
        else:
            tclfile.write("set_option -replicate_resources 0\n")

        for iotype in use_dedicated_io:
            tclfile.write(f"set_option -use_{iotype}_as_gpio 1\n")

        tclfile.write(f"set_option -place_option {place_option}\n")
        tclfile.write(f"set_option -route_option {route_option}\n")

        if len(include_dirs) > 0:
            # surround each include directory with quotes and join with semicolons
            dirlist = ";".join([f'"../{d}"' for d in include_dirs])
            tclfile.write(f"set_option -include_path {{{dirlist}}}\n")
            # three curly braces? yeah. two because I actually want to print one
            # within a format string, and the third to print the local variable "dirlist"

        tclfile.write("\n# Verilog files #\n")
        for vfile in srcs_verilog:
            tclfile.write(f'add_file -type verilog "../{vfile}"\n')
        tclfile.write("\n# VHDL files #\n")
        for vhdfile in srcs_vhdl:
            tclfile.write(f'add_file -type vhdl "../{vhdfile}"\n')
        for vhdmemfile in srcs_vhdl_mem:
            tclfile.write(f'add_file -type vhdl "../{vhdmemfile}"\n')
            tclfile.write(f'set_file_prop "../{vhdmemfile}" -lib {{mem}}\n')

        tclfile.write("\n\n")
        tclfile.write(f'add_file -type cst "../{src_phys_constraints}"\n')
        tclfile.write(f'add_file -type sdc "../{src_clk_constraints}"\n')

        # and now, the actual operation
        tclfile.write("\nrun all\n")
        # tclfile.write("\nrun syn\n")


def create_project_dirs():
    cwds = []
    # hex_val = f"{getrandbits(32):08X}"
    for place_option in place_options:
        for route_option in route_options:
            projfolder = project_folder_prefix + f"P{place_option}R{route_option}"
            Path.mkdir(Path(projfolder), exist_ok=True)
            make_tcl_file(projfolder, place_option, route_option)
            # with open(f"{projfolder}/randomizer_password.v", "w+") as pwd_fil:
            #     pwd_fil.write("/* Auto generated password file\n")
            #     pwd_fil.write(
            #         " * Created "
            #         + datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            #         + "\n"
            #     )
            #     pwd_fil.write("*/\n\n")
            #     pwd_fil.write(f"localparam bit [31:0] password = 32'h{hex_val};\n")
            cwds.append(projfolder)
    return cwds
    # for i in range(num_random_iterations):
    #     hex_val = f"{getrandbits(32):08X}"

    #     projfolder = project_folder_prefix + f"P{place_option}R{route_option}_{hex_val}"
    #     Path.mkdir(Path(projfolder), exist_ok=True)
    #     make_tcl_file(projfolder, place_option, route_option)

    #     with open(f"{projfolder}/randomizer_password.v", "w+") as pwd_fil:
    #         pwd_fil.write("/* Auto generated password file\n")
    #         pwd_fil.write(
    #             " * Created "
    #             + datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    #             + "\n"
    #         )
    #         pwd_fil.write("*/\n\n")
    #         pwd_fil.write(f"localparam bit [31:0] password = 32'h{hex_val};\n")

    #     # new_gwide = Thread(
    #     #     target=lambda: subprocess.run([gw_ide_cmd, "proj.tcl"], cwd=projfolder)
    #     # )
    #     # procs.append(new_gwide)
    #     # new_gwide.start()
    #     # procs.append([gw_ide_cmd, "proj.tcl"])
    #     cwds.append(projfolder)
    return cwds


def create_proc(projfolder: str):
    return subprocess.Popen(
        [gw_ide_cmd, "proj.tcl"],
        cwd=projfolder,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
        universal_newlines=True,
    )


def listen_for_progress(progress_queue: Queue, sub: subprocess.Popen, cwds_index: int):
    state = "Synthesis"  # / "Place & Route"
    # loop and listen
    while True:
        line = sub.stdout.readline()
        if not line:
            break  # eof reached, subprocess is complete
        m = re.search(r"\[([0-9]+)%\]", line)
        if m:
            progress_queue.put((cwds_index, state, int(m.group(1))))
            if int(m.group(1)) == 100:
                state = "Place & Route"


def run_threads(cwds):
    # multi-producer, single consume queue
    progress_buffer = Queue(maxsize=10)

    total_threads = len(cwds)

    completed_threads = 0
    procs = []
    progress_threads = []
    next_start_cwd = 0
    running_threads = 0

    progress = Progress(
        TextColumn("[progress.description]{task.description}"),
        BarColumn(),
        TaskProgressColumn(),
    )
    progress.start()
    progtasks = []
    taskstates = []

    while completed_threads < total_threads:
        # start tasks
        # will rerun when necessary to add more tasks
        while (running_threads < num_simultaneous_threads) and (
            next_start_cwd < len(cwds)
        ):
            newproc = create_proc(cwds[next_start_cwd])
            t = Thread(
                target=listen_for_progress,
                args=(progress_buffer, newproc, next_start_cwd),
            )
            t.start()
            procs.append(newproc)
            progress_threads.append(t)
            progtasks.append(
                [
                    next_start_cwd,
                    progress.add_task(
                        f"[green]{cwds[next_start_cwd]}-Synthesis", total=100
                    ),
                ]
            )
            taskstates.append(False)
            next_start_cwd += 1
            running_threads += 1

        # anything finished?
        for th_num, th in enumerate(progress_threads):
            if not th.is_alive():
                # we can now remove this thread from the lists
                completed_threads += 1
                running_threads -= 1
                procs.pop(th_num)
                progress_threads.pop(th_num)
                progress.remove_task(progtasks[th_num][1])
                progtasks.pop(th_num)
                taskstates.pop(th_num)

        # check for progress updates
        try:
            newprogress = progress_buffer.get(timeout=0.05)

            # figure out which task id
            cwds_idx = newprogress[0]
            p_idx = None
            for pnum, p in enumerate(progtasks):
                if cwds_idx == p[0]:
                    p_idx = pnum
            if p_idx is not None:
                if newprogress[1] == "Place & Route" and not taskstates[p_idx]:
                    taskstates[p_idx] = True  # now in PnR
                    progress.reset(progtasks[p_idx][1])
                    for t in progress.tasks:
                        if t.id == progtasks[p_idx][1]:
                            t.description = f"[cyan]{cwds[cwds_idx]}-Place & Route"
                progress.update(progtasks[p_idx][1], completed=newprogress[2])

        except Empty:
            pass

    progress.stop()


if __name__ == "__main__":
    run_threads(create_project_dirs())
