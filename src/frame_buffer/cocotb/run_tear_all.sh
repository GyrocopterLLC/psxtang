#!/bin/bash
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/frame_buffer/cocotb
for dl in 0 1 3; do
  FBT_FRAMES=300 FBT_IL_DELAY=$dl SIM_BUILD=sim_build_tear_d$dl make -f test_fb_tear.mk > tear_d$dl.log 2>&1 &
done
FBT_FRAMES=300 FBT_INTERLACE=0 SIM_BUILD=sim_build_tear_prog make -f test_fb_tear.mk > tear_prog.log 2>&1 &
wait
for t in d0 d1 d3 prog; do echo "== $t"; grep -E "frames checked|AssertionError|WARNING  cocotb.frame|PASS |FAIL " tear_$t.log | head -4; done
