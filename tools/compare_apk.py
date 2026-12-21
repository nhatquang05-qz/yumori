"""Compare debug APKs. Pass --preset or --allow (one source path per line)."""
import argparse
import configparser
import csv
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile


def section(name):
    if name.startswith("lib/"):
        return "native"
    if name.endswith(".dex"):
        return "dex"
    return "assets" if name.startswith("assets/") else "android"


def inventory(path):
    entries = {}
    sizes = dict.fromkeys(("native", "dex", "assets", "android"), 0)
    with ZipFile(path) as apk:
        for info in apk.infolist():
            name = info.filename
            if name in entries:
                raise ValueError(f"Duplicate ZIP entry {name}")
            # Reading to EOF also verifies the entry CRC.
            with apk.open(info) as stream:
                digest = hashlib.file_digest(stream, "sha256").hexdigest()
            entries[name] = (info.compress_size, digest)
            sizes[section(name)] += info.compress_size
    payload = sum(sizes.values())
    sizes["total"] = path.stat().st_size
    sizes["overhead"] = sizes["total"] - payload
    with path.open("rb") as stream:
        return entries, sizes, hashlib.file_digest(stream, "sha256").hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("--csv", type=Path, default=Path("docs/D5.6.6.2-assets.csv"))
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--allow", type=Path)
    group.add_argument("--preset", help="Name of the trial preset in export_presets.cfg")
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.allow:
        allowed = set(args.allow.read_text(encoding="utf-8-sig").splitlines())
    else:
        cfg = configparser.ConfigParser(interpolation=None, strict=False)
        cfg.read("export_presets.cfg", encoding="utf-8")
        def exclusions(label):
            item = next(s for s in cfg.values() if s.get("name") == f'"{label}"')
            return set(map(str.strip, item["exclude_filter"].strip('"').split(",")))
        allowed = exclusions(args.preset) - exclusions("Android AdMob Test")
    with args.csv.open(encoding="utf-8-sig", newline="") as f:
        index = {r["apk_path"]: r for r in csv.DictReader(f)}
    a, old, sha_a = inventory(args.before)
    b, new, sha_b = inventory(args.after)
    expected = {k for k, row in index.items() if row["source"] in allowed}
    expected |= {"assets/" + p + ".import" for p in allowed if p.endswith(".png")}
    for p in allowed:
        if p.endswith(".tscn"):
            remap = "assets/" + p + ".remap"
            expected.add(remap)
            with ZipFile(args.before) as z:
                path = z.read(remap).decode().split('path="res://')[1].split('"')[0]
                expected.add("assets/" + path)
    missing = sorted(expected - (a.keys() - b.keys()))
    unknown = sorted(allowed - {r["source"] for r in index.values()}
                     - {p for p in allowed if p.endswith(".tscn")})
    mismatch = sorted(k for k, r in index.items() if a.get(k) !=
                      (int(r["apk_bytes"]), r["sha256_imported"]))
    changes = []
    for k in sorted(a.keys() | b.keys()):
        if a.get(k) == b.get(k):
            continue
        left, right = a.get(k, (0, None)), b.get(k, (0, None))
        kind = "added" if k not in a else "removed" if k not in b else "changed"
        changes.append(dict(path=k, source=index.get(k, {}).get("source"), kind=kind,
                            before=left[0], after=right[0], identical=left[1] == right[1]))
    outside = [r["path"] for r in changes if r["path"].startswith("assets/")
               and r["path"] not in expected]
    retained = [k for k in a.keys() & b.keys() if k.endswith(".ctex")]
    altered = sorted(k for k in retained if a[k][1] != b[k][1])
    delta = {k: old[k] - new[k] for k in old}
    report = dict(before=old, after=new, sha256=[sha_a, sha_b], saved=delta,
                  percent=100 * delta["total"] / old["total"], crc="OK",
                  retained_textures=len(retained), altered_textures=altered,
                  outside_assets=outside, missing_exclusions=missing,
                  unknown_sources=unknown, csv_mismatch=mismatch)
    args.out.write_text(json.dumps(dict(report, entries=changes), indent=2), encoding="utf-8")
    print(json.dumps(report, ensure_ascii=True))
    if altered or missing or unknown or mismatch or any(k in index for k in outside):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
