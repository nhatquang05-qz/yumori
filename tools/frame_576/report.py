"""Read local 576 measurements. HUD arrays are ordered schedule, flush, refresh, render, canvas."""

import ast
import itertools
import json
import re
import statistics as st
import sys
from pathlib import Path

if len(sys.argv) < 3:
    raise SystemExit("Usage: py report.py <results folder> <label> [label ...]")
o = Path(sys.argv[1])


def info(name):
    a, t = json.loads((o / f"m{name}.json").read_text())
    assert not a[7] and t == sorted(set(t))
    gaps = [(b - c) / 1e6 for c, b in itertools.pairwise(t)]
    bins = [0] * 6
    for ms in gaps:
        bins[max(0, min(5, round(ms / 16.76) - 1))] += 1
    v = []
    m = []
    cams = set()
    guests = set()
    modes = set()
    pages = set()
    for line in (o / f"m{name}.log").read_text(encoding="utf8").splitlines():
        if not re.match(r"^\s*\d+\.", line):
            continue
        ts = float(line.split()[0]) * 1e9
        if not t[0] <= ts <= t[-1]:
            continue
        if "Y575 stat " in line:
            data = line.split("Y575 stat ")[1]
            guests.add(data.split("n=")[1].split()[0])
            modes.add(data[0])
            cams.add(data.split("cam=")[-1])
            if ts >= t[0] + 2.95e9:
                v.append(
                    [
                        float(re.search(k + r"=([\d.]+)", data)[1])
                        for k in ["calls", "prim", "cpu", "physics", "tex"]
                    ]
                )
        if "Y576 hud " in line and ts >= t[0] + 2.95e9:
            pages.add(int(line.split("page=")[1].split()[0]))
            m.append([ast.literal_eval(i) for i in re.findall(r"\[.*?\]", line)])
    h = [[sum(c) for c in zip(*(p[i] for p in m))] for i in range(2)]
    if guests != {"7"} or len(modes) != 1 or not v:
        raise SystemExit(
            f"Reject {name}: guests={guests}, modes={modes}, samples={len(v)}"
        )
    print(
        name,
        "".join(sorted(modes)),
        ",".join(sorted(guests)),
        len(cams),
        a[2],
        *[round(st.mean(x), 2) for x in zip(*v)],
    )
    if a[8]:
        print(
            "frames/fps/p50/p95/max/slow",
            a[1:7],
            "slow %",
            round(a[6] * 100 / len(gaps), 2),
        )
        print("interval bins", bins, "device before/after", a[8:])
        print("HUD windows", len(m), "counts/us", h, "pages", pages)


print(
    "label mode guests cameras fps calls primitives process_ms physics_ms texture_MiB"
)
for n in sys.argv[2:]:
    info(n)
