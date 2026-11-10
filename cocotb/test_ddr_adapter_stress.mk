# Stress test of src/psx/psx_ddr_adapter_cdc.vhd alone, see test_ddr_adapter_stress.py.
#
#   make -f test_ddr_adapter_stress.mk
#   STRESS_SEED=5 STRESS_REQS=20000 make -f test_ddr_adapter_stress.mk
#   STRESS_WAVE=1 ...   (write ddr_adapter_stress.fst)

SIM ?= nvc
TOPLEVEL_LANG ?= vhdl
SIM_BUILD ?= sim_build_ddrstress

SRC := $(PWD)/../src
PSX := $(SRC)/psx

VHDL_LIB_ORDER ?= MEM
VHDL_SOURCES_MEM ?= $(SRC)/cdc_fifo.vhd

# VHDL copy of src/cdc_pulse.sv
VHDL_SOURCES ?= $(PWD)/cdc_pulse.vhd
ADAPTER_VHD ?= $(PSX)/psx_ddr_adapter_cdc.vhd
VHDL_SOURCES += $(ADAPTER_VHD)

TOPLEVEL = psx_ddr_adapter_cdc
COCOTB_TEST_MODULES = test_ddr_adapter_stress

ifeq ($(SIM),nvc)
COMPILE_ARGS ?= --relaxed
SIM_ARGS += --ieee-warnings=off
ifneq ($(STRESS_WAVE),)
SIM_ARGS += --wave=ddr_adapter_stress.fst
endif
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
