
# This file is public domain, it can be freely copied without restrictions.
# SPDX-License-Identifier: CC0-1.0

# Makefile

SIM ?= nvc
TOPLEVEL_LANG ?= vhdl

# use VHDL_SOURCES for VHDL files
# use VERILOG_SOURCES gor Verilog/SystemVerilog files
VHDL_SOURCES_GW ?= $(PWD)/prim_sim_dsp.vhd
VHDL_SOURCES ?= $(PWD)/test_gte_dsp_accum.vhd

VHDL_LIB_ORDER ?= GW

# COCOTB_TOPLEVEL is the name of the toplevel module in your Verilog or VHDL file
COCOTB_TOPLEVEL = test_gte_dsp_accum

# COCOTB_TEST_MODULES is the basename of the Python test file(s)
COCOTB_TEST_MODULES = test_gte_dsp_accum

COMPILE_ARGS ?= --relaxed
SIM_ARGS += --wave=gte_dsp_accum.fst

# include cocotb's make rules to take care of the simulator setup
include $(shell cocotb-config --makefiles)/Makefile.sim
