#!/bin/bash
# 288 pixel lines (6 bursts, 4 requested while the line is shown): original read-ahead (prefetch 2) vs new (3)
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/frame_buffer/cocotb
N=${FBT_FRAMES:-80}
run() { # name prefetch stall interlace
  FBT_FRAMES=$N FBT_PREFETCH=$2 FBT_STALL_NS=$3 FBT_INTERLACE=$4 FBT_WIDTH=288 FBT_VOUT_WIDTH=288 FBT_PIXDIV=2 FBT_HBLANK=237 FBT_HBP=300 \
    SIM_BUILD=sim_build_w_p$2 make -f test_fb_tear.mk > w_$1.log 2>&1
}
# build both variants first (sequentially, shared build dirs), then run in parallel
N=1 run build2 2 0 1; N=1 run build3 3 0 1
run p3_s0     3 0    1 &
run p2_s500   2 500  1 &
run p3_s500   3 500  1 &
run p2_s900   2 900  1 &
wait
run p3_s900   3 900  1 &
run p3_s900pr 3 900  0 &
run p3_s1300  3 1300 1 &
run p2_s0     2 0    1 &
wait
for t in p3_s0 p2_s0 p2_s500 p3_s500 p2_s900 p3_s900 p3_s900pr p3_s1300; do
  echo "== $t"; grep -E "frames checked|rows checked|AssertionError|error:|PASS |FAIL " w_$t.log | grep -v "pytest not found" | head -4
done
