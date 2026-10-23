# Let's try to get the whole dang thing in here.
# Or at least just the VHDL parts until I can figure out somehow to
# do mixed language simulation on cocotb. NVC don't fail me now


SIM ?= nvc
TOPLEVEL_LANG ?= vhdl

VHDL_LIB_ORDER ?= MEM

VHDL_SOURCES_MEM ?= $(PWD)/../sim/system/src/mem/SyncFifo.vhd
VHDL_SOURCES_MEM += $(PWD)/../sim/system/src/mem/RamMLAB.vhd
VHDL_SOURCES_MEM += $(PWD)/../sim/system/src/mem/SyncFifoFallThroughMLAB.vhd
VHDL_SOURCES_MEM += $(PWD)/../sim/system/src/mem/dpram.vhd
VHDL_SOURCES_MEM += $(PWD)/../rtl/SyncFifoFallThrough.vhd
VHDL_SOURCES_MEM += $(PWD)/cdc_fifo.vhd

VHDL_SOURCES ?= $(PWD)/../rtl/export.vhd
VHDL_SOURCES += $(PWD)/../rtl/pJoypad.vhd
VHDL_SOURCES += $(PWD)/../rtl/memctrl.vhd
VHDL_SOURCES += $(PWD)/../rtl/dma.vhd
VHDL_SOURCES += $(PWD)/../rtl/timer.vhd
VHDL_SOURCES += $(PWD)/../rtl/irq.vhd
VHDL_SOURCES += $(PWD)/../rtl/memorymux.vhd
VHDL_SOURCES += $(PWD)/../sim/system/src/mem/dpram.vhd
VHDL_SOURCES += $(PWD)/../rtl/datacache.vhd
VHDL_SOURCES += $(PWD)/../rtl/divider.vhd
VHDL_SOURCES += $(PWD)/../rtl/cpu.vhd
VHDL_SOURCES += $(PWD)/../rtl/pGTE.vhd
VHDL_SOURCES += $(PWD)/../rtl/gte_mac0_clk1x.vhd
VHDL_SOURCES += $(PWD)/../rtl/gte_mac123_clk1x.vhd
VHDL_SOURCES += $(PWD)/../rtl/gte_UNRDivide.vhd
VHDL_SOURCES += $(PWD)/../rtl/gte_clk1x.vhd
VHDL_SOURCES += $(PWD)/../rtl/pGPU.vhd
VHDL_SOURCES += $(PWD)/../rtl/justifier_sensor.vhd
VHDL_SOURCES += $(PWD)/../rtl/mul9s.vhd
VHDL_SOURCES += $(PWD)/../rtl/mul32u.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_cpu2vram.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_crosshair.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_dither.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_fillVram.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_line.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_overlay.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_pixelpipeline.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_poly.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_rect.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_videoout_async.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_videoout_sync.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_videoout.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_vram2cpu.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu_vram2vram.vhd
VHDL_SOURCES += $(PWD)/../rtl/gpu.vhd
VHDL_SOURCES += $(PWD)/savestate_stub.vhd
# VHDL_SOURCES += $(PWD)/../rtl/savestates.vhd
VHDL_SOURCES += $(PWD)/../rtl/statemanager.vhd
VHDL_SOURCES += $(PWD)/../rtl/exp2.vhd
VHDL_SOURCES += $(PWD)/../rtl/spu_ram.vhd
VHDL_SOURCES += $(PWD)/../rtl/spu_gauss.vhd
VHDL_SOURCES += $(PWD)/../rtl/spu.vhd

VHDL_SOURCES += $(PWD)/psx_top_wspu.vhd
VHDL_SOURCES += $(PWD)/cdc_pulse.vhd
VHDL_SOURCES += $(PWD)/psx_ddr_adapter_cdc.vhd
VHDL_SOURCES += $(PWD)/psx_top_ddr_adapter.vhd

TOPLEVEL = psx_top_ddr_adapter

COCOTB_TEST_MODULES = test_psx_ddr_adapter

# for ghdl
ifeq ($(SIM),ghdl)
SIM_ARGS ?= --fst=psx_ghdl.fst --ieee-asserts=disable
EXTRA_ARGS ?= --std=08 -frelaxed
endif

# for nvc
ifeq ($(SIM),nvc)
COMPILE_ARGS ?= --relaxed
SIM_ARGS += --wave=psx_wspu_gte1x.fst --dump-arrays
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
