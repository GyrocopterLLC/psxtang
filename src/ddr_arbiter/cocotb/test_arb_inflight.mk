# ddr_arbiter with a slow, deep DDR3 controller model: read data must go back to the right port.
#   make -f test_arb_inflight.mk
#   ARB_DIR=$PWD/arb_before make -f test_arb_inflight.mk SIM_BUILD=sim_build_inflight_before   (the
#   arbiter before the in-flight read limit)
SIM ?= verilator
TOPLEVEL_LANG ?= verilog
SIM_BUILD ?= sim_build_inflight
ARB_DIR ?= $(PWD)/..
VERILOG_SOURCES = $(ARB_DIR)/ddr_arbiter.sv $(PWD)/../fifo_sc_ssram.sv
TOPLEVEL = ddr_arbiter
COCOTB_TEST_MODULES = test_arb_inflight
COMPILE_ARGS += +define+SIM -Wno-fatal
include $(shell cocotb-config --makefiles)/Makefile.sim
