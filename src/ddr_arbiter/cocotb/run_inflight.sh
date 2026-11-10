#!/bin/bash
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/ddr_arbiter/cocotb
ARB_CYCLES=10 make -f test_arb_inflight.mk > /dev/null 2>&1
ARB_CYCLES=10 ARB_DIR=$PWD/arb_before SIM_BUILD=sim_build_inflight_before make -f test_arb_inflight.mk > /dev/null 2>&1
make -f test_arb_inflight.mk > inflight_new.log 2>&1 &
ARB_DIR=$PWD/arb_before SIM_BUILD=sim_build_inflight_before make -f test_arb_inflight.mk > inflight_before.log 2>&1 &
ARB_LAT=40 ARB_QDEPTH=8 make -f test_arb_inflight.mk > inflight_new_fast.log 2>&1 &
ARB_LAT=40 ARB_QDEPTH=8 ARB_DIR=$PWD/arb_before SIM_BUILD=sim_build_inflight_before make -f test_arb_inflight.mk > inflight_before_fast.log 2>&1 &
wait
for f in inflight_before inflight_new inflight_before_fast inflight_new_fast; do
  echo "== $f"; grep -E "WARNING|reads answered|PASS |FAIL |rror" $f.log | grep -v pytest | head -4
done
