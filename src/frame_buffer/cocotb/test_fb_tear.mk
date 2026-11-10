# Tearing check of the interlaced frame buffer, see test_fb_tear.py.
#
#   make -f test_fb_tear.mk
#   FBT_INTERLACE=0 make -f test_fb_tear.mk                  (progressive input)
#   FB_DIR=../../frame_buffer_interlaced_old make -f test_fb_tear.mk   (another copy)

SIM ?= verilator
TOPLEVEL_LANG ?= verilog
SIM_BUILD ?= sim_build_tear

FB_DIR ?= $(PWD)/../../frame_buffer_interlaced
VERILOG_SOURCES = $(FB_DIR)/fb_top.sv
VERILOG_SOURCES += $(FB_DIR)/fb_mem_control.sv
VERILOG_SOURCES += $(FB_DIR)/fb_write_control.sv
VERILOG_SOURCES += $(FB_DIR)/fb_read_control.sv
VERILOG_SOURCES += $(PWD)/../../cdc_fifo_ssram.sv
VERILOG_SOURCES += $(PWD)/../../cdc_dualff.sv
VERILOG_SOURCES += $(PWD)/../../cdc_pulse.sv

TOPLEVEL = frame_buffer_top
COCOTB_TEST_MODULES = test_fb_tear

# a small output mode: 128 x 64 active, 208 x 72 total (about 202 us per frame)
COMPILE_ARGS += +define+SIM -Wno-fatal
# wide lines (six bursts, HDMI-like blanking): FBT_WIDTH=288 FBT_VOUT_WIDTH=288 FBT_PIXDIV=2 FBT_HBLANK=237 FBT_HBP=300
FBT_VOUT_WIDTH ?= 128
FBT_HBP ?= 64
COMPILE_ARGS += -GVOUT_WIDTH=$(FBT_VOUT_WIDTH) -GVOUT_HEIGHT=64
COMPILE_ARGS += -GVOUT_H_FRONT_PORCH=8 -GVOUT_H_SYNC_WIDTH=8 -GVOUT_H_BACK_PORCH=$(FBT_HBP)
COMPILE_ARGS += -GVOUT_V_FRONT_PORCH=2 -GVOUT_V_SYNC_WIDTH=2 -GVOUT_V_BACK_PORCH=4

# FBT_PREFETCH=2 builds the original read-ahead (one burst of DDR3 latency allowed)
ifdef FBT_PREFETCH
COMPILE_ARGS += -GPREFETCH_BURSTS=$(FBT_PREFETCH)
endif
# FBT_FIFO=32 builds the 32 word output FIFO (with FBT_PREFETCH=3: the first read-ahead fix)
ifdef FBT_FIFO
COMPILE_ARGS += -GOUT_FIFO_DEPTH=$(FBT_FIFO)
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
