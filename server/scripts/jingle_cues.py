#!/usr/bin/env python3
"""Stop the station's crossfade from eating short station IDs.

AzuraCast applies its station-wide fade to every track, jingles included.
A 2 s fade in and 2 s fade out swallows a 2 to 4 s ID whole. This sets each
file under a folder (default "Station IDs/") to:

    fade_in = 0, fade_out = 0, cue_in = 0, cue_out = length,
    cross_start_next = length - --overlap

Three traps it handles:
  * If a file's extra_metadata holds ONLY "amplify", AzuraCast emits no cue or
    fade data at all for it, so per-file fades are silently ignored. Setting
    the cue fields makes it emit the full block.
  * A PUT of extra_metadata replaces the whole object, so the existing
    "amplify" is read back and kept.
  * The API reports length truncated to whole seconds, so cue_out from it can
    end an ID up to 1 s early. Pass --local pointing at your own copies of the
    media folder to use exact durations (ffprobe) instead.

The overlap INTO a jingle is decided by the song that is ending, not by the
jingle, so nothing set here stops a song's own fade-out from playing over the
first moments of an ID. See docs/07-station-ids.md.

  jingle_cues.py                 # dry run
  jingle_cues.py --apply

Needs AZURACAST_URL and AZURACAST_API_KEY (see azuracast.py).
"""
from __future__ import annotations

import argparse
import math
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from azuracast import Client  # noqa: E402


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--folder", default="Station IDs/", help="media path prefix of your IDs")
    ap.add_argument("--station", type=int, default=1)
    ap.add_argument("--overlap", type=float, default=0.0,
                    help="seconds before the ID ends that the next song may start (default 0)")
    ap.add_argument("--local", type=Path, help="local copy of the media folder, for exact durations")
    ap.add_argument("--apply", action="store_true")
    args = ap.parse_args()

    if not args.local:
        print("note: without --local, cue_out comes from the API's whole-second length and may end "
              "each ID up to 1 s early", file=sys.stderr)
    api = Client()
    files = [m for m in api.get(f"/station/{args.station}/files") if m["path"].startswith(args.folder)]
    if not files:
        print(f"no files under {args.folder!r}")
        return 1
    for m in files:
        cur = api.get(f"/station/{args.station}/file/{m['id']}")
        length = float(cur["length"])
        if args.local:
            local = args.local.expanduser() / m["path"]
            out = subprocess.run(["ffprobe", "-v", "quiet", "-show_entries", "format=duration", "-of", "csv=p=0",
                                  str(local)], capture_output=True, text=True).stdout.strip()
            if out:
                # never past the server's own length by more than the truncation
                length = min(float(out), length + 0.999)
        meta = {k: v for k, v in (cur.get("extra_metadata") or {}).items() if v is not None}
        # Round DOWN: AzuraCast silently drops cross_start_next if it is even
        # a fraction past cue_out, and cue_out past the real length.
        cue_out = math.floor(length * 1000) / 1000
        start_next = math.floor(max(0.0, cue_out - args.overlap) * 1000) / 1000
        meta.update(fade_in=0, fade_out=0, cue_in=0, cue_out=cue_out, cross_start_next=start_next)
        if args.apply:
            api.put(f"/station/{args.station}/file/{m['id']}", {"extra_metadata": meta})
        print(f"{'set' if args.apply else '[dry run]'} {m['path']}: {meta}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
