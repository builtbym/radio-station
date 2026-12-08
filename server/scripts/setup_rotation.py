#!/usr/bin/env python3
"""Create or update the rotation playlists described in rotation.json, fill
them from .m3u files, and set the station's duplicate prevention window.

Dry run by default: it prints every API call it would make. Add --apply to
make them.

  export AZURACAST_URL=https://YOUR_SERVER AZURACAST_API_KEY=YOUR_API_KEY
  setup_rotation.py ../azuracast/rotation.json --m3u-dir ./out
  setup_rotation.py ../azuracast/rotation.json --m3u-dir ./out --apply

Notes that matter:
  * Playlist import matches on the path inside the station's media folder, so
    the .m3u paths must be relative to the media root (match_exportify.py
    writes them that way if --library points at the folder you upload).
  * Importing ADDS to a playlist. Re-running against a filled playlist does
    not remove tracks that have since left your .m3u.
  * The duplicate window lives in the station's backend_config. The script
    reads the whole object, changes one key and sends the whole object back,
    because a partial object risks resetting the keys it leaves out.
  * Saving station settings does not regenerate the running Liquidsoap
    config. Restart the backend afterwards (see docs/06-rotation.md).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from azuracast import Client  # noqa: E402

PLAYLIST_KEYS = ("name", "type", "weight", "order", "play_per_songs", "is_jingle", "avoid_duplicates")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("config", type=Path)
    ap.add_argument("--m3u-dir", type=Path, help="folder holding the .m3u files named in the config")
    ap.add_argument("--apply", action="store_true", help="actually call the API (default is a dry run)")
    args = ap.parse_args()

    cfg = json.loads(args.config.read_text())
    sid = cfg.get("station_id", 1)
    api = Client()
    say = (lambda m: print(m)) if args.apply else (lambda m: print(f"[dry run] {m}"))

    existing = {p["name"]: p for p in api.get(f"/station/{sid}/playlists")}
    for spec in cfg["playlists"]:
        body = {k: spec[k] for k in PLAYLIST_KEYS if k in spec}
        body.setdefault("source", "songs")
        body.setdefault("is_enabled", True)
        body.setdefault("is_jingle", False)
        if spec["name"] in existing:
            pid = existing[spec["name"]]["id"]
            say(f"PUT /station/{sid}/playlist/{pid}  {json.dumps(body)}")
            if args.apply:
                api.put(f"/station/{sid}/playlist/{pid}", body)
        else:
            say(f"POST /station/{sid}/playlists  {json.dumps(body)}")
            pid = api.post(f"/station/{sid}/playlists", body)["id"] if args.apply else "NEW"

        m3u = spec.get("m3u")
        if m3u and args.m3u_dir:
            path = args.m3u_dir / m3u
            if not path.exists():
                print(f"  skip import: {path} not found")
                continue
            lines = sum(1 for l in path.read_text().splitlines() if l and not l.startswith("#"))
            say(f"POST /station/{sid}/playlist/{pid}/import  playlist_file={path.name} ({lines} entries)")
            if args.apply:
                res = api.upload(f"/station/{sid}/playlist/{pid}/import", "playlist_file", path.name, path.read_bytes())
                print(f"  {res.get('message', res) if isinstance(res, dict) else res}")

    window = cfg.get("duplicate_prevention_time_range")
    if window is not None:
        station = api.get(f"/admin/station/{sid}")
        backend = station.get("backend_config") or {}
        before = backend.get("duplicate_prevention_time_range")
        backend["duplicate_prevention_time_range"] = window
        say(f"PUT /admin/station/{sid}  backend_config.duplicate_prevention_time_range {before} -> {window} "
            f"(whole backend_config, {len(backend)} keys)")
        if args.apply:
            api.put(f"/admin/station/{sid}", {"backend_config": backend})
            after = api.get(f"/admin/station/{sid}").get("backend_config") or {}
            print(f"  read back: {after.get('duplicate_prevention_time_range')}, {len(after)} keys")
    if args.apply:
        print("Done. Restart the backend so Liquidsoap picks up station-level changes.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
