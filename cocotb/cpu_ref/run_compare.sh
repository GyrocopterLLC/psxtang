#!/bin/bash
# Full-system sim with the reference CPU and with the current one (same DDR latency seed),
# CPU waveforms and end-of-run dumps kept per run in cpu_ref/<name>/.
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/cocotb
run() {   # name cpu_vhd
  mkdir -p cpu_ref/$1
  rm -f sdramdump.bin ddr3dump.bin vramdump.bin regdump.txt test_psx.wav test_psx_frame*.jpg
  DDR_SEED=1234 SIM_BUILD=sim_build_cmp_$1 CPU_VHD=$2 PSX_WAVE=cpu_ref/$1/cpu.fst WAVE_ARGS='--include=*icpu*' \
    make -f test_psx_hw.mk > cpu_ref/$1/log.txt 2>&1
  cp sdramdump.bin ddr3dump.bin vramdump.bin regdump.txt test_psx.wav cpu_ref/$1/ 2>/dev/null
  cp test_psx_frame*.jpg cpu_ref/$1/ 2>/dev/null
  grep -E "PASS |FAIL " cpu_ref/$1/log.txt
}
run ref $PWD/cpu_ref/cpu_fastfetch_before_brcand.vhd
run new $PWD/../src/psx/cpu_fastfetch.vhd
echo ALLDONE
