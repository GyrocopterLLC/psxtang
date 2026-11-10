# Lockstep equivalence of src/psx/dma.vhd against dma_ref.vhd (an earlier copy, entity dma_ref).
# dma_lockstep_tb.vhd and dma_lockstep_ports.txt are generated from dma.vhd's port list.
#
#   make -f test_dma_lockstep.mk
#   DMA_VHD=other.vhd make -f test_dma_lockstep.mk     (check another version against dma_ref)

SIM ?= nvc
TOPLEVEL_LANG ?= vhdl
SIM_BUILD ?= sim_build_dmalock

SRC := $(PWD)/../src
PSX := $(SRC)/psx

VHDL_LIB_ORDER ?= MEM
VHDL_SOURCES_MEM ?= $(PSX)/SyncFifo.vhd
VHDL_SOURCES_MEM += $(PSX)/SyncFifoFallThrough.vhd

DMA_VHD ?= $(PSX)/dma.vhd
VHDL_SOURCES ?= $(DMA_VHD)
VHDL_SOURCES += $(PWD)/dma_ref.vhd
VHDL_SOURCES += $(PWD)/dma_lockstep_tb.vhd

TOPLEVEL = dma_lockstep_tb
COCOTB_TEST_MODULES = test_dma_lockstep

ifeq ($(SIM),nvc)
COMPILE_ARGS ?= --relaxed
SIM_ARGS += --ieee-warnings=off
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
