# Makefile for cocotb

# defaults

SIM ?= ghdl
TOPLEVEL_LANG ?= vhdl

VHDL_SOURCES_GW ?= $(PWD)/prim_sim_dsp.vhd

VHDL_SOURCES ?= $(PWD)/../rtl/pGTE.vhd
VHDL_SOURCES += $(PWD)/gte_top.vhd
VHDL_SOURCES += $(PWD)/../sim/system/src/mem/dpram.vhd
VHDL_SOURCES += $(PWD)/../rtl/gte_sim.vhd
# VHDL_SOURCES += $(PWD)/../rtl/gte_sim_slow.vhd
# VHDL_SOURCES += $(PWD)/../rtl/gte_sim_late_trigger.vhd
VHDL_SOURCES += $(PWD)/../rtl/gte_mac0.vhd
# VHDL_SOURCES += $(PWD)/../rtl/gte_mac123.vhd
# VHDL_SOURCES += $(PWD)/gte_mac123_dsp_prepostadder.vhd
VHDL_SOURCES += $(PWD)/gte_mac123_dsp_shifta.vhd
VHDL_SOURCES += $(PWD)/../rtl/gte_UNRDivide.vhd



# VERILOG_INCLUDE_DIRS ?=

# use VHDL_SOURCES for VHDL files

# TOPLEVEL is the name of the toplevel module in your Verilog or VHDL file
TOPLEVEL = gte_top

# MODULE is the basename of the Python test file
COCOTB_TEST_MODULES = test_gte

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
# EXTRA_ARGS += --trace --trace-structs --trace-fst

# for ghdl
# COMPILE_ARGS ?= --std=08 -frelaxed
SIM_ARGS ?= --fst=dump.fst --ieee-asserts=disable
EXTRA_ARGS ?= --std=08 -frelaxed

# include cocotb's make rules to take care of the simulator setup
include $(shell cocotb-config --makefiles)/Makefile.sim
