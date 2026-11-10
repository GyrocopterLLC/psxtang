#!/bin/bash
# Short (end of line) writes: fb_mem_control wrote one extra word past the line end in the cycle the
# WRITE state ended (mem_wr_en_o compared against MEM_BURST_SIZE, not m_words_to_write). Line widths
# that end in a partial burst: 520 (a partial 16-byte word too) and 512 (Crash), plus 576 (whole
# bursts). fb_wrfix_before/ = the same RTL with the old comparison.
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/frame_buffer/cocotb
N=${FBT_FRAMES:-30}
run() { # name variant width stall gap interlace
  local dir=$PWD/../../frame_buffer_interlaced
  [ "$2" = old ] && dir=$PWD/fb_wrfix_before
  FB_DIR=$dir FBT_FRAMES=$N FBT_STALL_NS=$4 FBT_STALL_GAP=$5 FBT_INTERLACE=$6 \
    FBT_WIDTH=$3 FBT_VOUT_WIDTH=$3 FBT_PIXDIV=2 FBT_HBLANK=199 FBT_HBP=300 FBT_MEM_SIZE=23 \
    SIM_BUILD=sim_build_x_$2_$3 make -f test_fb_tear.mk > x_$1.log 2>&1
}
for w in 520 512 576; do N=1 run build_new_$w new $w 0 3000 1 & N=1 run build_old_$w old $w 0 3000 1 & done; wait
run old_520      old 520 0    3000 1 &
run new_520      new 520 0    3000 1 &
run new_512      new 512 0    3000 1 &
run new_576      new 576 0    3000 1 &
wait
run new_520_s1800   new 520 1800 6000 1 &
run new_520pr_s1800 new 520 1800 6000 0 &
run new_512_s1800   new 512 1800 6000 1 &
run new_576_s1800   new 576 1800 6000 1 &
wait
for t in old_520 new_520 new_512 new_576 new_520_s1800 new_520pr_s1800 new_512_s1800 new_576_s1800; do
  echo "== $t"; grep -E "writes past|rows checked|frames checked|WARNING.*pixel|AssertionError|error:|PASS |FAIL " x_$t.log | grep -v "pytest not found" | head -6
done
