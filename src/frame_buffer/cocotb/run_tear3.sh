#!/bin/bash
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/frame_buffer/cocotb
FBT_FRAMES=400 SIM_BUILD=sim_build_tear_new make -f test_fb_tear.mk > tear_new.log 2>&1 &
FBT_FRAMES=400 SIM_BUILD=sim_build_tear_old FB_DIR=$PWD/fb_interlaced_before make -f test_fb_tear.mk > tear_old.log 2>&1 &
FBT_FRAMES=400 FBT_INTERLACE=0 SIM_BUILD=sim_build_tear_prog make -f test_fb_tear.mk > tear_prog.log 2>&1 &
wait
for f in tear_new tear_old tear_prog; do echo "== $f"; grep -E "frames checked|AssertionError|WARNING  cocotb.frame|PASS |FAIL " $f.log | head -5; done
