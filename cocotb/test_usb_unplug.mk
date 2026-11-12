# usb_host_wb on an empty low speed port, see test_usb_unplug.py.
#
#   make -f test_usb_unplug.mk
#   USB_SV=other.sv make -f test_usb_unplug.mk     (run against another copy)

SIM ?= icarus
TOPLEVEL_LANG ?= verilog
SIM_BUILD ?= sim_build_usbu

USB_SV ?= $(PWD)/../src/usb_host_wb.sv
VERILOG_SOURCES = $(USB_SV) $(PWD)/../src/usb_softphy.v $(PWD)/usb_unplug_tb.v
COMPILE_ARGS += -g2012

TOPLEVEL = usb_unplug_tb
COCOTB_TEST_MODULES = test_usb_unplug

include $(shell cocotb-config --makefiles)/Makefile.sim
