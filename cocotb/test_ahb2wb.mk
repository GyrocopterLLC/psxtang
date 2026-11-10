# ahb2wb_pipelined (src/ahb2wb_pipelined.sv), see test_ahb2wb.py.
#
#   make -f test_ahb2wb.mk
#   AHB2WB_SV=other.sv make -f test_ahb2wb.mk     (run against another copy)

SIM ?= icarus
TOPLEVEL_LANG ?= verilog
SIM_BUILD ?= sim_build_ahb2wb
WAVES ?= 0

AHB2WB_SV ?= $(PWD)/../src/ahb2wb_pipelined.sv
VERILOG_SOURCES = $(AHB2WB_SV)
COMPILE_ARGS += -g2012

TOPLEVEL = ahb2wb_pipelined
COCOTB_TEST_MODULES = test_ahb2wb

include $(shell cocotb-config --makefiles)/Makefile.sim
