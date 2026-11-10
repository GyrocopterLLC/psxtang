#!/bin/bash
# Write path: per-burst request queue (frame_buffer_interlaced) vs the single pending flag and shared
# address register it replaced (fb_wr_old: same RTL otherwise). 576 pixel lines, pixels encode their
# line and burst, so a burst written to the wrong address is caught. A sim input burst (48 pixels)
# takes about 1.8 us, so a write that waits longer than that is where the old path goes wrong.
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/frame_buffer/cocotb
N=${FBT_FRAMES:-40}
run() { # name variant stall gap interlace [il_delay]
  local dir=$PWD/../../frame_buffer_interlaced
  [ "$2" = old ] && dir=$PWD/fb_wr_old
  FB_DIR=$dir FBT_FRAMES=$N FBT_STALL_NS=$3 FBT_STALL_GAP=$4 FBT_INTERLACE=$5 FBT_IL_DELAY=${6:-1} \
    FBT_WIDTH=576 FBT_VOUT_WIDTH=576 FBT_PIXDIV=2 FBT_HBLANK=199 FBT_HBP=300 FBT_MEM_SIZE=23 \
    SIM_BUILD=sim_build_q_$2 make -f test_fb_tear.mk > q_$1.log 2>&1
}
N=1 run build_new new 0 3000 1; N=1 run build_old old 0 3000 1
run new_s0      new 0    3000 1 &
run new_s0_d0   new 0    3000 1 0 &
run new_s0pr    new 0    3000 0 &
run old_s1300   old 1300 3000 1 &
wait
run new_s1300   new 1300 3000 1 &
run old_s1800   old 1800 6000 1 &
run new_s1800   new 1800 6000 1 &
run new_s1800pr new 1800 6000 0 &
wait
for t in new_s0 new_s0_d0 new_s0pr old_s1300 new_s1300 old_s1800 new_s1800 new_s1800pr; do
  echo "== $t"; grep -E "frames checked|rows checked|WARNING.*pixel|AssertionError|error:|PASS |FAIL " q_$t.log | grep -v "pytest not found" | head -5
done
