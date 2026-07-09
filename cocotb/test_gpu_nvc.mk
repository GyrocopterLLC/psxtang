# This file is public domain, it can be freely copied without restrictions.
# SPDX-License-Identifier: CC0-1.0

# Makefile

SIM ?= nvc
TOPLEVEL_LANG ?= vhdl

VHDL_LIB_ORDER ?= MEM

# use VHDL_SOURCES for VHDL files
# use VERILOG_SOURCES gor Verilog/SystemVerilog files
VHDL_SOURCES_MEM ?= $(PWD)/../sim/system/src/mem/SyncFifo.vhd
VHDL_SOURCES_MEM += $(PWD)/../sim/system/src/mem/RamMLAB.vhd
VHDL_SOURCES_MEM += $(PWD)/../sim/system/src/mem/dpram.vhd
VHDL_SOURCES_MEM += $(PWD)/../rtl/SyncFifoFallThrough.vhd

VHDL_SOURCES ?= $(PWD)/../rtl/pGPU.vhd
VHDL_SOURCES += $(PWD)/../sim/system/src/mem/dpram.vhd
VHDL_SOURCES += $(PWD)/../rtl/mul9s.vhd
VHDL_SOURCES += $(PWD)/../rtl/mul32u.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_fillVram.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_cpu2vram.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_vram2vram.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_vram2cpu.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_line.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_rect.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_poly.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_pixelpipeline.vhd
VHDL_SOURCES += $(PWD)/../rtl/divider.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_dither.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_videoout_sync.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_videoout_async.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_overlay.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_crosshair.vhd
VHDL_SOURCES += $(PWD)/../rtl/justifier_sensor.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_videoout.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu.vhd

# COCOTB_TOPLEVEL is the name of the toplevel module in your Verilog or VHDL file
COCOTB_TOPLEVEL = gpu 

# COCOTB_TEST_MODULES is the basename of the Python test file(s)
COCOTB_TEST_MODULES = test_gpu_nvc
COMPILE_ARGS ?= --relaxed
SIM_ARGS += --wave=gpu.fst

# include cocotb's make rules to take care of the simulator setup
include $(shell cocotb-config --makefiles)/Makefile.sim
