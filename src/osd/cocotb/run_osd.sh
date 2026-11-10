#!/bin/bash
# osd_apb at the HDMI mode (1280 x 720) and at 640 x 480 (other OSD pixel size)
source ~/.venv/bin/activate
cd /mnt/d/Documents/GitHub/psxtang/src/osd/cocotb
make -f test_osd.mk > osd_720.log 2>&1 &
OSD_H_ACTIVE=640 OSD_H_TOTAL=800 OSD_V_ACTIVE=480 OSD_V_TOTAL=525 SIM_BUILD=sim_build_480 make -f test_osd.mk > osd_480.log 2>&1 &
wait
for f in osd_480 osd_720; do
  echo "== $f"; grep -E "INFO .*(OSD|disabled)|WARNING|Error|error:|PASS |FAIL " $f.log | grep -v pytest | head -12
done
