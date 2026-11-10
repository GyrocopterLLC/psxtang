# cd_image host check

Checks that `psxtang-firmware/cd/cd_image.c` builds the same disc table and serves the same sector
data as Main_MiSTer's PSX CD code. Run it in WSL or Linux:

    sh run.sh

- `mister_ref.cpp` contains MiSTer's `load_cue`, `send_cue_and_metadata` and `psx_read_cd`, copied
  verbatim from Main_MiSTer `support/psx/psx.cpp` (the line ranges are noted in the file). Only the
  MiSTer file and user_io calls are stubbed, using stdio.
- `ours_main.c` builds the firmware's `cd_image.c` against `shim/`: FatFS on stdio (`SD:` maps to
  `$CD_ROOT`) and the bridge registers in RAM. Each request goes through `cd_image_service()`, and
  idle calls in between let the read-ahead cache run.
- `run_compare.py` generates five cue layouts:
  - one data track
  - redump-style multi-bin with CRLF line endings and spaces in the path
  - single .bin with INDEX 00 pregaps
  - PREGAP lines
  - multi-bin without pregaps, plus REM and CATALOG lines

  For each layout it compares the 400 disc table words and a hash of every requested sector. The
  requests cover the whole disc in order, plus random seeks and short sequential runs.

Region and LibCrypt (word 3 of the table) are left out of the comparison; the reference is called
with 0 for both.
