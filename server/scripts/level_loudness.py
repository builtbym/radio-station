#!/usr/bin/env python3
"""Even out loudness across the library with a per-track gain, not a compressor.

Measures each file's integrated loudness (LUFS) and true peak (dBTP) with
ffmpeg's ebur128 filter, works out a gain that brings it to --target without
pushing its peaks past --ceiling, and (with --apply) stores that gain as the
track's "amplify" value in AzuraCast. Liquidsoap applies it at playout, so no
file is rewritten and every change is reversible.

The formula, and the trap it avoids:

    want = target - lufs
    gain = want                         if want <= 0   (turning down: always fine)
    gain = min(want, max(0, ceil - tp)) if want  > 0   (turning up: only to the ceiling)

The obvious min(target - lufs, ceiling - tp) makes a quiet, dynamic track
QUIETER whenever one transient sits near full scale: a -18 LUFS track with a
-0.1 dBTP peak would be cut by 0.9 dB instead of being left alone. Here the
ceiling only ever limits a boost. Tracks that stay under target this way are
the price of not compressing; leave them.

Measure the audio that actually airs: if you edit a local file after
uploading, measure the server copy instead.

  level_loudness.py measure --library ~/Music/Library --out gains.csv
  level_loudness.py apply gains.csv                 # dry run
  level_loudness.py apply gains.csv --apply

Needs: Python 3.9+, ffmpeg on PATH. Applying also needs AZURACAST_URL and
AZURACAST_API_KEY (see azuracast.py).
"""
from __future__ import annotations

import argparse
import csv
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

AUDIO_EXT = {".mp3", ".m4a"}


def measure_one(path: Path) -> tuple[float, float] | None:
    err = subprocess.run(
        ["ffmpeg", "-nostats", "-hide_banner", "-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"],
        capture_output=True, text=True,
    ).stderr
    summary = err[err.rfind("Summary:"):]
    i = re.search(r"I:\s+(-?[\d.]+) LUFS", summary)
    # ffmpeg prints the true-peak value under a "True peak:" header on a line labelled "Peak:".
    tp = re.search(r"True peak:\s+Peak:\s+(-?[\d.]+|-inf) dBFS", summary)
    if not i or not tp or tp.group(1) == "-inf":
        return None
    return float(i.group(1)), float(tp.group(1))


def gain_for(lufs: float, tp: float, target: float, ceiling: float) -> float:
    want = target - lufs
    g = want if want <= 0 else min(want, max(0.0, ceiling - tp))
    return round(g, 1)


def cmd_measure(args) -> int:
    root = args.library.expanduser()
    files = sorted(p for p in root.rglob("*") if p.suffix.lower() in AUDIO_EXT and not p.name.startswith("."))
    with ThreadPoolExecutor(max_workers=args.jobs) as ex, open(args.out, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["path", "lufs", "true_peak", "gain"])
        for p, m in zip(files, ex.map(measure_one, files)):
            if m is None:
                print(f"could not measure: {p}", file=sys.stderr)
                continue
            w.writerow([str(p.relative_to(root)), m[0], m[1], gain_for(m[0], m[1], args.target, args.ceiling)])
    print(f"measured {len(files)} files -> {args.out}")
    return 0


def cmd_apply(args) -> int:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from azuracast import Client

    api = Client()
    sid = args.station
    by_path = {m["path"]: m for m in api.get(f"/station/{sid}/files")}
    rows = list(csv.DictReader(open(args.csv, newline="")))
    missing = 0
    for r in rows:
        media = by_path.get(r["path"])
        if not media:
            missing += 1
            continue
        # A PUT of extra_metadata REPLACES the whole object. Read it, change
        # amplify, send it all back, or any cue and fade values are wiped.
        current = api.get(f"/station/{sid}/file/{media['id']}").get("extra_metadata") or {}
        new = {k: v for k, v in current.items() if v is not None}
        new["amplify"] = float(r["gain"])
        if args.apply:
            api.put(f"/station/{sid}/file/{media['id']}", {"extra_metadata": new})
        else:
            print(f"[dry run] {r['path']}: amplify {current.get('amplify')} -> {new['amplify']}")
    print(f"{len(rows) - missing} files {'updated' if args.apply else 'would be updated'}, "
          f"{missing} not found on the station by path")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    m = sub.add_parser("measure")
    m.add_argument("--library", required=True, type=Path)
    m.add_argument("--out", required=True, type=Path)
    m.add_argument("--target", type=float, default=-14.0, help="LUFS integrated (default -14)")
    m.add_argument("--ceiling", type=float, default=-1.0, help="dBTP (default -1.0)")
    m.add_argument("--jobs", type=int, default=8)
    a = sub.add_parser("apply")
    a.add_argument("csv", type=Path)
    a.add_argument("--station", type=int, default=1)
    a.add_argument("--apply", action="store_true")
    args = ap.parse_args()
    return cmd_measure(args) if args.cmd == "measure" else cmd_apply(args)


if __name__ == "__main__":
    sys.exit(main())
