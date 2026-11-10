# ahb_to_mem_adapter (src/ddr3/ahb_to_mem.sv), the AE350's path to DDR3. See test_ahb_to_mem.py.
#
#   make -f test_ahb_to_mem.mk
#   AHB2MEM_SV=other.sv make -f test_ahb_to_mem.mk    (run against another copy)

SIM ?= icarus
TOPLEVEL_LANG ?= verilog
SIM_BUILD ?= sim_build_ahb2mem

AHB2MEM_SV ?= $(PWD)/../src/ddr3/ahb_to_mem.sv
VERILOG_SOURCES = $(AHB2MEM_SV)
COMPILE_ARGS += -g2012

TOPLEVEL = ahb_to_mem_adapter
COCOTB_TEST_MODULES = test_ahb_to_mem

include $(shell cocotb-config --makefiles)/Makefile.sim
