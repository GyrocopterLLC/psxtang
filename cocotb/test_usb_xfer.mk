# usb_host_wb XFER handling, see test_usb_xfer.py.
#
#   make -f test_usb_xfer.mk
#   USB_SV=other.sv make -f test_usb_xfer.mk     (run against another copy)

SIM ?= icarus
TOPLEVEL_LANG ?= verilog
SIM_BUILD ?= sim_build_usbx

USB_SV ?= $(PWD)/../src/usb_host_wb.sv
VERILOG_SOURCES = $(USB_SV) $(PWD)/../src/usb_softphy.v $(PWD)/usb_xfer_tb.v
COMPILE_ARGS += -g2012

TOPLEVEL = usb_xfer_tb
COCOTB_TEST_MODULES = test_usb_xfer

include $(shell cocotb-config --makefiles)/Makefile.sim
