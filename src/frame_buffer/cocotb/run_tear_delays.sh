#!/bin/bash
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/frame_buffer/cocotb
for dl in 0 1 3; do
  FBT_FRAMES=300 FBT_IL_DELAY=$dl SIM_BUILD=sim_build_tear_d$dl make -f test_fb_tear.mk > tear_d$dl.log 2>&1 &
done
wait
for dl in 0 1 3; do echo "== delay $dl"; grep -E "frames checked|AssertionError|WARNING  cocotb.frame|PASS |FAIL " tear_d$dl.log | head -4; done
