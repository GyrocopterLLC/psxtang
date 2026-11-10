#!/bin/bash
# 576 pixel lines (12 bursts, so read-ahead continues through the line even at 6 bursts):
# first fix (prefetch 3, 32 word FIFO, on hardware Nov 2026) vs deep (prefetch 6, 64 word FIFO).
# Output pixel 13.468 ns: a burst is about 646 ns, so 2 bursts of slack is about 1.3 us, 5 about 3.2 us.
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/frame_buffer/cocotb
N=${FBT_FRAMES:-60}
run() { # name prefetch fifo stall interlace [il_delay]
  FBT_FRAMES=$N FBT_PREFETCH=$2 FBT_FIFO=$3 FBT_STALL_NS=$4 FBT_INTERLACE=$5 FBT_IL_DELAY=${6:-1} \
    FBT_WIDTH=576 FBT_VOUT_WIDTH=576 FBT_PIXDIV=2 FBT_HBLANK=199 FBT_HBP=300 FBT_MEM_SIZE=${FBT_MEM_SIZE:-23} \
    SIM_BUILD=sim_build_d_p$2_f$3 make -f test_fb_tear.mk > d_$1.log 2>&1
}
if [ "$1" = "smoke" ]; then
  N=14 run smoke 6 64 0 1; grep -E "rows checked|frames checked|AssertionError|error:|PASS |FAIL " d_smoke.log | head; exit
fi
# build both variants first (shared build dirs), then run in parallel
N=1 run build3 3 32 0 1; N=1 run build6 6 64 0 1
run p6_s0      6 64 0    1 &
run p6_s0_d0   6 64 0    1 0 &
run p6_s0pr    6 64 0    0 &
run p3_s1300   3 32 1300 1 &
wait
run p6_s1300   6 64 1300 1 &
run p6_s2500   6 64 2500 1 &
run p6_s2500pr 6 64 2500 0 &
run p6_s3800   6 64 3800 1 &
wait
for t in p6_s0 p6_s0_d0 p6_s0pr p3_s1300 p6_s1300 p6_s2500 p6_s2500pr p6_s3800; do
  echo "== $t"; grep -E "frames checked|rows checked|AssertionError|error:|PASS |FAIL " d_$t.log | grep -v "pytest not found" | head -4
done
