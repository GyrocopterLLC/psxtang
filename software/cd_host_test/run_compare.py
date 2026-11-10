#!/usr/bin/env python3
"""Compare psxtang's cd_image.c with Main_MiSTer's psx.cpp CUE code on generated disc images.

Both programs get the same .cue and the same sector requests; the disc table words and a hash of
every sector must match. Build first (see README.md), then:  python3 run_compare.py
"""
import difflib
import os
import random
import re
import subprocess
import sys
import tempfile

SECTOR = 2352
REF = os.environ.get("MISTER_REF", "/tmp/mister_ref")
OURS = os.environ.get("OURS", "/tmp/ours")


def sector_bytes(tag, n):
    rng = random.Random(f"{tag}:{n}")
    return bytes(rng.getrandbits(8) for _ in range(SECTOR))


def write_bin(path, tag, count):
    with open(path, "wb") as f:
        for n in range(count):
            f.write(sector_bytes(tag, n))


def msf(sectors):
    return f"{sectors // 4500:02d}:{sectors // 75 % 60:02d}:{sectors % 75:02d}"


def case_single_track(d):
    write_bin(f"{d}/game.bin", "g", 300)
    return "game.cue", 'FILE "game.bin" BINARY\n  TRACK 01 MODE2/2352\n    INDEX 01 00:00:00\n'


def case_redump_multibin(d):
    os.makedirs(f"{d}/Some Game (USA)")
    cue = ""
    sizes = [300, 180, 150, 220]
    for i, n in enumerate(sizes):
        name = f"Some Game (USA) (Track {i + 1}).bin"
        write_bin(f"{d}/Some Game (USA)/{name}", f"t{i}", n)
        cue += f'FILE "{name}" BINARY\n'
        if i == 0:
            cue += "  TRACK 01 MODE2/2352\n    INDEX 01 00:00:00\n"
        else:
            cue += f"  TRACK {i + 1:02d} AUDIO\n    INDEX 00 00:00:00\n    INDEX 01 00:02:00\n"
    return "Some Game (USA)/Some Game (USA).cue", cue.replace("\n", "\r\n")


def case_single_bin_multitrack(d):
    # one .bin: data 300, then audio tracks with index 0 pregaps inside the file
    layout = [("MODE2/2352", 300, 0), ("AUDIO", 160, 150), ("AUDIO", 140, 75)]
    total = sum(n for _, n, _ in layout)
    write_bin(f"{d}/disc.bin", "s", total)
    cue = "FILE disc.bin BINARY\n"
    pos = 0
    for i, (kind, n, pre) in enumerate(layout):
        cue += f"  TRACK {i + 1:02d} {kind}\n"
        if i and pre:
            cue += f"    INDEX 00 {msf(pos)}\n"
            cue += f"    INDEX 01 {msf(pos + pre)}\n"
        else:
            cue += f"    INDEX 01 {msf(pos)}\n"
        pos += n
    return "disc.cue", cue


def case_pregap_command(d):
    # PREGAP lines: the pregap is not in the file
    write_bin(f"{d}/pg.bin", "p", 300 + 200 + 120)
    cue = ("FILE \"pg.bin\" BINARY\n"
           "  TRACK 01 MODE1/2352\n    INDEX 01 00:00:00\n"
           "  TRACK 02 AUDIO\n    PREGAP 00:02:00\n    INDEX 01 " + msf(300) + "\n"
           "  TRACK 03 AUDIO\n    PREGAP 00:01:00\n    INDEX 01 " + msf(500) + "\n")
    return "pg.cue", cue


def case_multibin_no_pregap(d):
    write_bin(f"{d}/a1.bin", "a1", 300)
    write_bin(f"{d}/a2.bin", "a2", 90)
    cue = ('REM comment line\nCATALOG 0000000000000\n'
           'FILE "a1.bin" BINARY\n  TRACK 01 MODE2/2352\n    INDEX 01 00:00:00\n'
           'FILE "a2.bin" BINARY\n  TRACK 02 AUDIO\n    INDEX 01 00:00:00\n')
    return "a.cue", cue


CASES = [case_single_track, case_redump_multibin, case_single_bin_multitrack, case_pregap_command,
         case_multibin_no_pregap]


def requests(end, seed):
    rng = random.Random(seed)
    req = [(lba, 3) for lba in range(0, end + 20)]               # whole disc, read-ahead running
    for _ in range(400):                                          # random seeks
        req.append((rng.randrange(0, end + 20), rng.randrange(0, 4)))
    for _ in range(10):                                           # short sequential runs
        start = rng.randrange(0, end)
        req += [(start + k, rng.randrange(0, 2)) for k in range(rng.randrange(2, 30))]
    return req


def run(cmd, stdin, env=None):
    out = subprocess.run(cmd, input=stdin, capture_output=True, text=True, env=env, check=True).stdout
    return re.sub(r"\x1b\[[0-9;]*m", "", out)   # MiSTer colours its log lines


def main():
    failed = 0
    for case in CASES:
        with tempfile.TemporaryDirectory() as d:
            cue_rel, cue = case(d)
            with open(f"{d}/{cue_rel}", "w", newline="") as f:
                f.write(cue)
            # first pass for the disc size
            ref0 = run([REF, f"{d}/{cue_rel}"], "")
            toc = [l for l in ref0.splitlines() if l.startswith("toc ")]
            if not toc:
                print(f"{case.__name__}: reference failed to load\n{ref0}")
                failed += 1
                continue
            end = int(toc[1].split()[2], 16)
            req = requests(end, case.__name__)
            ref = run([REF, f"{d}/{cue_rel}"], "\n".join(str(l) for l, _ in req) + "\n")
            ours_out = run([OURS, cue_rel], "\n".join(f"{l} {i}" for l, i in req) + "\n",
                           env=dict(os.environ, CD_ROOT=d))
            keep = ("toc ", "lba ", "LOAD", "SECTOR", "TOC")
            a = [l for l in ref.splitlines() if l.startswith(keep)]
            b = [l for l in ours_out.splitlines() if l.startswith(keep)]
            ntr = int(toc[0].split()[2], 16) & 0xFF
            assert len(toc) == 400 and int(toc[0].split()[1]) == 0
            if a == b:
                print(f"{case.__name__}: OK, {ntr} track(s), end LBA {end}, {len(req)} requests")
            else:
                failed += 1
                diff = list(difflib.unified_diff(a, b, "mister", "ours", n=1, lineterm=""))
                print(f"{case.__name__}: DIFFERS")
                print("\n".join(diff[:20]))
                print("\n".join(l for l in ours_out.splitlines() if not l.startswith(("lba ", "toc "))))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
