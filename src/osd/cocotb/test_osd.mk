# osd_apb (MiSTer OSD written through APB), see test_osd.py.
#   make -f test_osd.mk                                   (1280 x 720, the HDMI mode)
#   OSD_H_ACTIVE=640 OSD_H_TOTAL=800 OSD_V_ACTIVE=480 OSD_V_TOTAL=525 SIM_BUILD=sim_build_480 make -f test_osd.mk
SIM ?= verilator
TOPLEVEL_LANG ?= verilog
SIM_BUILD ?= sim_build_720
OSD_H_ACTIVE ?= 1280
OSD_H_TOTAL ?= 1650
OSD_V_ACTIVE ?= 720
OSD_V_TOTAL ?= 750
export OSD_H_ACTIVE OSD_H_TOTAL OSD_V_ACTIVE OSD_V_TOTAL
VERILOG_SOURCES = $(PWD)/tb_osd.sv $(PWD)/../osd_apb.sv $(PWD)/../osd.sv
TOPLEVEL = tb_osd
COCOTB_TEST_MODULES = test_osd
COMPILE_ARGS += -Wno-fatal -GH_ACTIVE=$(OSD_H_ACTIVE) -GH_TOTAL=$(OSD_H_TOTAL) -GV_ACTIVE=$(OSD_V_ACTIVE) -GV_TOTAL=$(OSD_V_TOTAL)
include $(shell cocotb-config --makefiles)/Makefile.sim
