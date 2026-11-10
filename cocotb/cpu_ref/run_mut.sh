#!/bin/bash
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/cocotb
mkdir -p cpu_ref/mut
DDR_SEED=1234 SIM_BUILD=sim_build_cmp_mut CPU_VHD=$PWD/cpu_ref/cpu_mut_brsel0.vhd PSX_WAVE=cpu_ref/mut/cpu.fst WAVE_ARGS='--include=*icpu*' \
  make -f test_psx_hw.mk > cpu_ref/mut/log.txt 2>&1
cp sdramdump.bin ddr3dump.bin vramdump.bin regdump.txt cpu_ref/mut/ 2>/dev/null
grep -E "PASS |FAIL " cpu_ref/mut/log.txt
