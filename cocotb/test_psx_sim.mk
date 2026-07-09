# Makefile for cocotb

SIM ?= nvc
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES ?= $(PWD)/prim_sim_dsp.v
VERILOG_SOURCES += $(PWD)/gte_mac123_dsp_shifta.sv

# VERILOG_INCLUDE_DIRS ?=

# use VHDL_SOURCES for VHDL files

# TOPLEVEL is the name of the toplevel module in your Verilog or VHDL file
TOPLEVEL = gte_mac123_dsp

# COCOTB_TEST_MODULES is the basename of the Python test file
COCOTB_TEST_MODULES = test_gte_dsp

# Example of how to add a verilog define
# this is equivalent to `define INSERT_ERROR in the .v file
# COMPILE_ARGS ?= -DINSERT_ERROR
# and this is how you'd do something like `define NUM_BITS 12
# COMPILE_ARGS ?= -DNUM_BITS=12

# for icarus verilog:
# COMPILE_ARGS ?= -DSIM
# WAVES ?= 1

# for verilator:
# COMPILE_ARGS ?= +define+SIM
# EXTRA_ARGS += --trace --trace-structs --trace-fst --trace-params

# for ghdl
# COMPILE_ARGS ?= --std=08 -frelaxed
# SIM_ARGS ?= --fst=dump.fst --ieee-asserts=disable
# EXTRA_ARGS ?= --std=08 -frelaxed

# for nvc
SIM_ARGS += --wave=test_gte.fst

# include cocotb's make rules to take care of the simulator setup
include $(shell cocotb-config --makefiles)/Makefile.sim
