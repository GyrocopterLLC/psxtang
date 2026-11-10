# Whole PSX core simulation built from the same sources as the Gowin hardware build (src/psx),
# with the DDR3 VRAM behind the real psx_ddr_adapter_cdc and the cocotb DDR model.
# File list and libraries follow the enabled VHDL files in psxtang.gprj. Keep them in step.
#
#   make -f test_psx_hw.mk
#   DDR_SEED=1234 make -f test_psx_hw.mk          (repeat a DDR latency pattern, see test_psx_ddr_adapter.py)
#   PSX_EXE=path/to/other.exe make -f test_psx_hw.mk
#   CPU_VHD=$(PWD)/../src/psx/cpu.vhd make -f test_psx_hw.mk    (the original fetch path)
#   PSX_WAVE=other.fst WAVE_ARGS='--include=*icpu*' make -f test_psx_hw.mk


SIM ?= nvc
TOPLEVEL_LANG ?= vhdl
SIM_BUILD ?= sim_build_hw

SRC := $(PWD)/../src
PSX := $(SRC)/psx

VHDL_LIB_ORDER ?= MEM

# library mem (RamMLAB before SyncFifoFallThroughMLAB, which instantiates it)
VHDL_SOURCES_MEM ?= $(PSX)/SyncFifo.vhd
VHDL_SOURCES_MEM += $(PSX)/RamMLAB.vhd
VHDL_SOURCES_MEM += $(PSX)/SyncFifoFallThrough.vhd
VHDL_SOURCES_MEM += $(PSX)/SyncFifoFallThroughMLAB.vhd
VHDL_SOURCES_MEM += $(PSX)/dpram_dif.vhd
VHDL_SOURCES_MEM += $(PSX)/spu/spram.vhd
VHDL_SOURCES_MEM += $(SRC)/cdc_fifo.vhd
VHDL_SOURCES_MEM += $(PSX)/dpram_same.vhd

# Gowin MULTALU27X18 model, used by gte_mac123_dsp_clk1x and gpu_reqVRAMwrap_dsp
VHDL_SOURCES ?= $(PWD)/prim_sim_dsp.vhd

VHDL_SOURCES += $(PSX)/export.vhd
VHDL_SOURCES += $(PSX)/pJoypad.vhd
VHDL_SOURCES += $(PSX)/memctrl.vhd
VHDL_SOURCES += $(PSX)/dma.vhd
VHDL_SOURCES += $(PSX)/timer.vhd
VHDL_SOURCES += $(PSX)/irq.vhd
VHDL_SOURCES += $(PSX)/memorymux.vhd
# simulation model of src/psx/dpram_same.vhd: that file drives its RAM signal from two processes,
# which resolves written '1' bits to 'X' in simulation (fine in synthesis)
VHDL_SOURCES += $(PWD)/dpram_sim.vhd
VHDL_SOURCES += $(PSX)/dpram_wt.vhd
VHDL_SOURCES += $(PSX)/datacache.vhd
VHDL_SOURCES += $(PSX)/divider.vhd
VHDL_SOURCES += $(PSX)/divider_lean.vhd
# cpu_fastfetch.vhd: same entity as cpu.vhd, shorter fetch path (see its header). Match psxtang.gprj.
CPU_VHD ?= $(PSX)/cpu_fastfetch.vhd
VHDL_SOURCES += $(CPU_VHD)

VHDL_SOURCES += $(PSX)/sio.vhd

VHDL_SOURCES += $(PSX)/dpram_memcard.vhd
VHDL_SOURCES += $(PSX)/memcard.vhd

VHDL_SOURCES += $(PSX)/dpram_joypad.vhd
VHDL_SOURCES += $(PSX)/joypad_pad.vhd
VHDL_SOURCES += $(PSX)/joypad_mem.vhd
VHDL_SOURCES += $(PSX)/joypad.vhd

VHDL_SOURCES += $(PSX)/cd_xa_zigzag.vhd
VHDL_SOURCES += $(PSX)/cd_xa.vhd
VHDL_SOURCES += $(PSX)/cd_top.vhd

VHDL_SOURCES += $(PSX)/dpram_mdec_11x64.vhd
VHDL_SOURCES += $(PSX)/mdec.vhd

# VHDL_SOURCES += $(PSX)/gte/pGTE.vhd
# VHDL_SOURCES += $(PSX)/gte/gte_mac0_clk1x.vhd
# VHDL_SOURCES += $(PSX)/gte/gte_mac123_dsp_clk1x.vhd
# VHDL_SOURCES += $(PSX)/gte/gte_UNRDivide.vhd
# VHDL_SOURCES += $(PSX)/gte/gte_clk1x.

VHDL_SOURCES += $(PSX)/gte/pGTE.vhd
VHDL_SOURCES += $(PSX)/gte/pGTEs.vhd
VHDL_SOURCES += $(PSX)/gte/gte_mac0.vhd
VHDL_SOURCES += $(PSX)/gte/gte_mac123s.vhd
VHDL_SOURCES += $(PSX)/gte/gte_UNRDivide.vhd
GTE_VHD ?= $(PSX)/gte/gte_small.vhd
VHDL_SOURCES += $(GTE_VHD)

VHDL_SOURCES += $(PSX)/gpu/pGPU.vhd
VHDL_SOURCES += $(PSX)/gpu/dpram_dif.vhd
VHDL_SOURCES += $(PSX)/gpu/justifier_sensor.vhd
VHDL_SOURCES += $(PSX)/gpu/mul9s.vhd
VHDL_SOURCES += $(PSX)/gpu/mul32u.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_cpu2vram.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_crosshair.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_dither.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_fillVram.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_line.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_overlay.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_reqVRAMwrap_dsp.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_pixelpipeline.vhd
POLY_VHD ?= $(PSX)/gpu/gpu_poly.vhd
VHDL_SOURCES += $(POLY_VHD)
VHDL_SOURCES += $(PSX)/gpu/gpu_rect.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_videoout_async.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_videoout_sync.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_videoout.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_vram2cpu.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu_vram2vram.vhd
VHDL_SOURCES += $(PSX)/gpu/gpu.vhd

VHDL_SOURCES += $(PSX)/savestate_stub.vhd
# exp2 and statemanager are black boxes in the Gowin build
VHDL_SOURCES += $(PWD)/hw_blackbox_stubs.vhd
VHDL_SOURCES += $(PSX)/spu/spu_ram.vhd
VHDL_SOURCES += $(PSX)/spu/spu_gauss.vhd
VHDL_SOURCES += $(PSX)/spu/spu.vhd
VHDL_SOURCES += $(PSX)/psx_top.vhd

# VHDL copy of src/cdc_pulse.sv
VHDL_SOURCES += $(PWD)/cdc_pulse.vhd
VHDL_SOURCES += $(PSX)/psx_ddr_adapter_cdc.vhd
VHDL_SOURCES += $(PWD)/psx_top_ddr_adapter.vhd

TOPLEVEL = psx_top_ddr_adapter

COCOTB_TEST_MODULES = test_psx_n00bdemo

# for nvc
ifeq ($(SIM),nvc)
COMPILE_ARGS ?= --relaxed
# SIM_ARGS += --wave=psx_hw.fst --dump-arrays
PSX_WAVE ?= psx_hw.fst
SIM_ARGS += --wave=$(PSX_WAVE) --ieee-warnings=off --dump-arrays=128 $(WAVE_ARGS)
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
