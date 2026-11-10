#!/bin/bash
# frame buffer read-ahead against DDR3 stalls: original (prefetch 2) vs new (3)
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/frame_buffer/cocotb
N=${FBT_FRAMES:-150}
run() { # name prefetch stall interlace delay
  FBT_FRAMES=$N FBT_PREFETCH=$2 FBT_STALL_NS=$3 FBT_INTERLACE=$4 FBT_IL_DELAY=$5 SIM_BUILD=sim_build_st_$1 \
    make -f test_fb_tear.mk > st_$1.log 2>&1 &
}
run p3_s0_il    3 0   1 1
run p3_s0_d0    3 0   1 0
run p3_s0_prog  3 0   0 1
run p2_s400     2 400 1 1
run p3_s400     3 400 1 1
run p2_s800     2 800 1 1
run p3_s800     3 800 1 1
run p3_s800prog 3 800 0 1
wait
for t in p3_s0_il p3_s0_d0 p3_s0_prog p2_s400 p3_s400 p2_s800 p3_s800 p3_s800prog; do
  echo "== $t"; grep -E "frames checked|rows checked|AssertionError|Error|error:|PASS |FAIL " st_$t.log | grep -v "pytest not found" | head -4
done
