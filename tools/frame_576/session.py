"""Collect SurfaceFlinger samples for the isolated D5.7.6 app only."""

import itertools
import json
import math
import os
import re
import shlex
import statistics as st
import subprocess as sp
import sys
import threading
import time
from pathlib import Path

if len(sys.argv) < 3 or not os.environ.get("ANDROID_SERIAL"):
    raise SystemExit(
        "Select ANDROID_SERIAL and pass an external output folder and tasks"
    )
if not __debug__:
    raise SystemExit("Run without -O to keep safety checks active")
out = Path(sys.argv[1]).resolve()
if not out.is_dir() or any((p / ".git").exists() for p in (out, *out.parents)):
    raise SystemExit("Choose an existing output folder outside Git")
kind = "m"
pkg = "com.yumori.resort.measure576"
act = pkg + "/com.godot.game.GodotApp"
adb = ["adb", "-s", os.environ["ANDROID_SERIAL"]]


def run(*args):
    return sp.check_output(adb + list(args), timeout=28, stderr=sp.DEVNULL)


def sh(s):
    return run("shell", s).decode("utf8", "replace").strip()


if not os.environ["ANDROID_SERIAL"] or sh("getprop ro.product.model") != "CPH2363":
    raise SystemExit("Select the approved OPPO CPH2363")
if "1080x2400" not in sh("wm size").splitlines()[-1]:
    raise SystemExit("Unexpected display size")


def pid():
    return sh("pidof " + pkg + " || true")


def guard():
    assert act in sh("dumpsys window | grep mCurrentFocus"), "lost focus"


def key(s):
    guard()
    sh("input keyevent KEYCODE_" + s)


def shot(name):
    guard()
    (out / (kind + name + ".png")).write_bytes(run("exec-out", "screencap", "-p"))


def logs(p):
    return run(
        "logcat",
        "-d",
        "-v",
        "monotonic",
        "--pid=" + p,
        "godot:V",
        "AndroidRuntime:E",
        "*:S",
    ).decode("utf8", "replace")


def start(i):
    assert not pid()
    assert sh("cmd package resolve-activity --brief " + pkg).endswith(act)
    r = sh("am start -W -n " + act)
    assert "COLD" in r
    p = pid()
    print(i, "activity", re.findall(r"TotalTime: (\d+)", r), p)
    for k in range(42):
        time.sleep(0.65)
        l = logs(p)
        if "Y575 ready" in l:
            break
    lines = [
        x for x in l.splitlines() if "Y575" in x or "Y576 config" in x or "ERROR" in x
    ]
    (out / (kind + i + ".log")).write_text(l, encoding="utf8")
    print(
        *[
            a[:280]
            for a in lines
            if any(p in a for p in ["HUD ms", "Y576 config", "ERROR", "Y575 ready"])
        ][-5:],
        sep="\n",
    )
    assert "Y575 ready" in l
    assert (
        "guests=7 renderer=gl_compatibility" in l
        and "quality=HIGH size=(1080, 2400)" in l
    )
    time.sleep(1.2)
    shot(i)


def stop():
    key("BACK")
    for j in range(20):
        time.sleep(0.5)
        if not pid():
            return
    raise RuntimeError("not closed")


def mem(p):
    data = sh("dumpsys meminfo " + p)
    return [
        sh("dumpsys battery | grep temperature"),
        sh("settings get system screen_brightness"),
        int(re.search(r"TOTAL PSS:\s*(\d+)", data)[1]),
        sh("dumpsys thermalservice | grep 'Thermal Status' | head -1"),
    ]


def actions(a):
    t = time.monotonic()
    if a == "pan":
        for i in range(24):
            guard()
            sh(
                "input swipe "
                + ("380 980 720 1270" if i % 2 == 0 else "720 1270 380 980")
                + " 900"
            )
            time.sleep(max(0.01, t + (i + 1) * 2.45 - time.monotonic()))
    if a == "ui":
        for i in range(5):
            guard()
            sh("input tap 982 849")
            time.sleep(2)
            guard()
            sh("input tap 925 617")
            time.sleep(4)
            key("BACK")
            time.sleep(max(0.01, t + (i + 1) * 11.8 - time.monotonic()))


def flag(mode):
    if len(mode) != 1:
        raise SystemExit("Expected one flag")
    guard()
    x = int((0.5 + "BFPLHMKCWVOITUSAEJQNZXYD".index(mode)) * 45)
    sh(f"input swipe {x} 86 {x} 86 420")
    time.sleep(1.6)
    trace = logs(pid())
    if mode in "QNZXY":
        assert re.findall(r"Y576 camera=(.)", trace)[-1] == mode
    else:
        assert re.findall(r"Y575 mode=(.)", trace)[-1] == mode, "wrong flag " + mode


def measure(name, mode, duration, action):
    if action not in ("none", "pan", "ui") or (action != "none" and duration != 60):
        raise SystemExit("Use none, or a 60-second pan/ui run")
    if (out / (kind + name + ".json")).exists():
        raise SystemExit("Sample already exists. Choose a fresh label.")
    p = pid()
    guard()
    (layer,) = [
        l
        for l in sh("dumpsys SurfaceFlinger --list").splitlines()
        if l.startswith("SurfaceView[" + act + "](BLAST)#")
    ]

    def snap():
        rows = sh("dumpsys SurfaceFlinger --latency " + shlex.quote(layer)).splitlines()
        return {
            int(x.split()[1])
            for x in rows
            if re.fullmatch(r"\d+\s+\d+\s+\d+", x.strip())
            and 0 < int(x.split()[1]) < 2**63 - 1
        }

    if mode != "-":
        flag(mode)
    before = mem(p) if duration >= 45 else []
    v = snap()
    t = max(v)
    prev = v
    missing = 0
    s = time.monotonic()
    errs = []

    def do():
        try:
            actions(action)
        except (sp.SubprocessError, AssertionError, OSError, ValueError) as e:
            errs.append(e)

    thread = threading.Thread(target=do)
    thread.start()
    while max(v) - t < duration * 1000000000:
        assert time.monotonic() - s < duration + 8
        time.sleep(0.47)
        cur = snap()
        if not cur:
            continue
        if prev.isdisjoint(cur):
            missing += 1
        prev = cur
        v.update(cur)
    thread.join()
    guard()
    assert not errs, errs
    after = mem(p) if duration >= 45 else []
    frames = sorted(x for x in v if t <= x < t + duration * 1000000000)
    gaps = sorted((y - x) / 1e6 for x, y in itertools.pairwise(frames))
    stats = [
        name,
        len(frames),
        round(len(frames) / duration, 2),
        round(st.median(gaps), 2),
        round(gaps[math.ceil(0.95 * len(gaps)) - 1], 2),
        round(max(gaps), 2),
        sum(x > 50 for x in gaps),
        missing,
        before,
        after,
    ]
    print(stats, flush=True)
    (out / (kind + name + ".json")).write_text(json.dumps([stats, frames]))
    assert pid() == p and missing == 0
    (out / (kind + name + ".log")).write_text(logs(p), encoding="utf8")
    if duration >= 60 or name.endswith(("1", "3")):
        shot(name)


for task in sys.argv[2:]:
    if not re.fullmatch(r"[a-zA-Z0-9:_-]+", task):
        raise SystemExit("Invalid task label")
    if task.startswith("boot"):
        start(task)
    elif task.startswith("flag"):
        flag(task[4:])
    elif task == "stop":
        stop()
    elif task.startswith("capture"):
        shot(task)
    else:
        n, m, d, a = task.split(":")
        measure(n, m, int(d), a)
