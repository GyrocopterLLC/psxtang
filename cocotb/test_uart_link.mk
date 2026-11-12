# uart_link + uart_loader + apb_console (cocotb/tb_uart_link.sv), see test_uart_link.py.
#
#   make -f test_uart_link.mk

SIM ?= icarus
TOPLEVEL_LANG ?= verilog
SIM_BUILD ?= sim_build_uartlink
WAVES ?= 0

SRC = $(PWD)/../src
VERILOG_SOURCES = $(PWD)/tb_uart_link.sv $(SRC)/uart_link.sv $(SRC)/apb_console.sv \
                  $(SRC)/uart_loader_adc_dual.sv $(SRC)/uart_fixed.sv $(SRC)/reset_sync.sv $(SRC)/cdc_pulse.sv
COMPILE_ARGS += -g2012

TOPLEVEL = tb_uart_link
COCOTB_TEST_MODULES = test_uart_link

include $(shell cocotb-config --makefiles)/Makefile.sim
