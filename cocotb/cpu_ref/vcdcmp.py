#!/usr/bin/env python3
"""Compare two FST waveforms signal by signal, streaming (fst2vcd), matched by full name.

    python3 vcdcmp.py a.fst b.fst [max_reports] [exclude_suffix ...]

Every value change of every signal present in both files must happen at the same time with the
same value. Signals present in only one file are listed and skipped. Exit code 1 on a difference.
"""
import subprocess
import sys


def open_vcd(path):
    p = subprocess.Popen(["fst2vcd", path], stdout=subprocess.PIPE, text=True, bufsize=1 << 20)
    return p.stdout


def read_header(f):
    """Returns {id: [names]} for the file's variables."""
    ids = {}
    scope = []
    for line in f:
        t = line.split()
        if not t:
            continue
        if t[0] == "$scope":
            scope.append(t[2])
        elif t[0] == "$upscope":
            scope.pop()
        elif t[0] == "$var":
            # $var type size id name [range] $end
            vid = t[3]
            name = ".".join(scope + [t[4]])
            if len(t) > 6 and t[5] != "$end":
                name += t[5]
            ids.setdefault(vid, []).append(name)
        elif t[0] == "$enddefinitions":
            return ids
    return ids


def changes(f, ids, keep):
    """Yields (time, {name: value}) for each timestamp, only names in keep."""
    time = None
    cur = {}
    for line in f:
        if not line or line[0] == "$":
            continue
        c = line[0]
        if c == "#":
            if time is not None and cur:
                yield time, cur
            time = int(line[1:])
            cur = {}
            continue
        if c in "bBrR":
            val, vid = line[1:].split()
        else:
            val, vid = line[0], line[1:].strip()
        for n in ids.get(vid, ()):
            if n in keep:
                cur[n] = val.lstrip("0") if c in "bB" else val
    if time is not None and cur:
        yield time, cur


def main():
    a, b = sys.argv[1], sys.argv[2]
    maxrep = int(sys.argv[3]) if len(sys.argv) > 3 else 20
    # signals whose name ends with one of these are skipped (don't-care intermediates)
    excl = tuple(sys.argv[4:])
    fa, fb = open_vcd(a), open_vcd(b)
    ia, ib = read_header(fa), read_header(fb)
    na = {n for v in ia.values() for n in v}
    nb = {n for v in ib.values() for n in v}
    keep = {n for n in na & nb if not (excl and n.split("[")[0].endswith(excl))}
    if excl:
        print(f"excluded: {sorted(n for n in na & nb if n not in keep)}")
    print(f"{len(keep)} signals compared, {len(na - nb)} only in {a}, {len(nb - na)} only in {b}")
    for n in sorted(na - nb)[:10]:
        print("  only in first: ", n)
    for n in sorted(nb - na)[:10]:
        print("  only in second:", n)
    ga, gb = changes(fa, ia, keep), changes(fb, ib, keep)
    reports = 0
    steps = 0
    last = 0
    for (ta, ca), (tb, cb) in zip(ga, gb):
        steps += 1
        last = ta
        if ta != tb or ca != cb:
            if ta != tb:
                print(f"time mismatch: {ta} vs {tb}")
            else:
                diff = sorted(set(ca) ^ set(cb) | {n for n in ca if n in cb and ca[n] != cb[n]})
                print(f"t={ta}: {len(diff)} signals differ, e.g. " +
                      ", ".join(f"{n}={ca.get(n)}/{cb.get(n)}" for n in diff[:4]))
            reports += 1
            if reports >= maxrep:
                break
    rest_a = next(ga, None)
    rest_b = next(gb, None)
    if reports == 0 and (rest_a is None) != (rest_b is None):
        print("one file has more value changes than the other")
        reports += 1
    if not keep or steps == 0:
        print("nothing was compared")
        reports += 1
    print(f"{steps} timestamps compared up to t={last}, {reports} differences")
    sys.exit(1 if reports else 0)


if __name__ == "__main__":
    main()
