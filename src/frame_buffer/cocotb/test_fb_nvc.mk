
# This file is public domain, it can be freely copied without restrictions.
# SPDX-License-Identifier: CC0-1.0

# Makefile

SIM ?= nvc
TOPLEVEL_LANG ?= vhdl

# use VHDL_SOURCES for VHDL files
# use VERILOG_SOURCES gor Verilog/SystemVerilog files

VERILOG_SOURCES ?= $(PWD)/../fb_top.sv
VERILOG_SOURCES += $(PWD)/../fb_mem_control.sv
VERILOG_SOURCES += $(PWD)/../fb_write_control.sv
VERILOG_SOURCES += $(PWD)/../fb_read_control.sv
VERILOG_SOURCES += $(PWD)/../../cdc_fifo_ssram.sv

VHDL_SOURCES ?= $(PWD)/fb_top.vhd

# COCOTB_TOPLEVEL is the name of the toplevel module in your Verilog or VHDL file
COCOTB_TOPLEVEL = frame_buffer_top

# COCOTB_TEST_MODULES is the basename of the Python test file(s)
COCOTB_TEST_MODULES = test_fb

COMPILE_ARGS ?= --relaxed
SIM_ARGS += --wave=framebuffer.fst

# include cocotb's make rules to take care of the simulator setup
include $(shell cocotb-config --makefiles)/Makefile.sim
