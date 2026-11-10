# cd_bridge (src/cd_bridge.vhd) driving the real cd_top, see test_cd_bridge.py.
#
#   make -f test_cd_bridge.mk
#   CD_WAVE=1 make -f test_cd_bridge.mk      (also write cd_bridge.fst)

SIM ?= nvc
TOPLEVEL_LANG ?= vhdl
SIM_BUILD ?= sim_build_cd

SRC := $(PWD)/../src
PSX := $(SRC)/psx

VHDL_LIB_ORDER ?= MEM

VHDL_SOURCES_MEM ?= $(PSX)/SyncFifo.vhd
VHDL_SOURCES_MEM += $(PSX)/SyncFifoFallThrough.vhd
VHDL_SOURCES_MEM += $(PSX)/dpram_dif.vhd

# single driver model of dpram_same.vhd (entity work.dpram, see its header). It must be in work,
# as in the Gowin project: a mem.dpram reference is not an error in Gowin synthesis, the instance
# is silently left out (cd_top's RAMs were missing on hardware that way).
VHDL_SOURCES ?= $(PWD)/dpram_sim.vhd
VHDL_SOURCES += $(PSX)/dpram_wt.vhd
VHDL_SOURCES += $(PSX)/cd_xa_zigzag.vhd
VHDL_SOURCES += $(PSX)/cd_xa.vhd
VHDL_SOURCES += $(PSX)/cd_top.vhd
# BRIDGE_VHD=other.vhd runs the test against another copy (mutation checks)
BRIDGE_VHD ?= $(SRC)/cd_bridge.vhd
VHDL_SOURCES += $(BRIDGE_VHD)
VHDL_SOURCES += $(PWD)/cd_bridge_tb.vhd

TOPLEVEL = cd_bridge_tb
COCOTB_TEST_MODULES = test_cd_bridge

ifeq ($(SIM),nvc)
COMPILE_ARGS ?= --relaxed
SIM_ARGS += --ieee-warnings=off
ifneq ($(CD_WAVE),)
SIM_ARGS += --wave=cd_bridge.fst
endif
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
