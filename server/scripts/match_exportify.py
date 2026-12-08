#!/usr/bin/env python3
"""Match Spotify playlists (exported with Exportify) against a local music library.

For each Exportify CSV this writes an .m3u of the library files that match,
with paths relative to the library root, ready for AzuraCast's playlist import
(which matches on path). It also writes a report of tracks you do not own yet.

Matching reads the artist and title TAGS of your files with ffprobe, not the
filenames. Both sides are normalized first (case, accents, "&" vs "and",
parentheticals, "feat.", remaster/live/edit suffixes, leading "The").

Tiers:
  1. exact     normalized artist and title are equal
  2. fuzzy     same artist, title similarity >= --threshold (default 0.85)
  3. check     title-only similarity >= threshold under a different artist.
               NOT added to the playlist: in practice these are usually a
               different song that shares a title. They are listed in the
               report so you can look.

Usage:
  match_exportify.py --library ~/Music/Library --out ./out Heavy.csv Medium.csv ...

Needs: Python 3.9+, ffprobe on PATH. No third-party packages.
"""
from __future__ import annotations

import argparse
import csv
import difflib
import json
import os
import re
import subprocess
import sys
import unicodedata
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

AUDIO_EXT = {".mp3", ".m4a"}  # .m4p is DRM-locked and cannot be broadcast

VERSION_SUFFIX = re.compile(
    r"\s+-\s+(?:\d{4}\s+)?(?:remaster(?:ed)?|live|deluxe|mono|stereo|single version|"
    r"album version|radio edit|mix|expanded|demo|acoustic|instrumental|edit|version)\b.*$"
)


def norm(s: str, artist: bool = False) -> str:
    s = unicodedata.normalize("NFKD", s or "")
    s = "".join(c for c in s if not unicodedata.combining(c)).lower()
    s = s.replace("&", " and ")
    s = re.sub(r"\(.*?\)|\[.*?\]", " ", s)
    s = re.split(r"\s(?:feat\.?|ft\.?|featuring)\s", s)[0]
    s = VERSION_SUFFIX.sub("", s)
    s = re.sub(r"[^a-z0-9 ]+", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    if artist and s.startswith("the "):
        s = s[4:]
    return s


def first_artist(field: str) -> str:
    # Exportify joins multiple artists with commas in "Artist Name(s)".
    return (field or "").split(",")[0].strip()


def probe(path: Path) -> tuple[str, str, str] | None:
    try:
        out = subprocess.run(
            ["ffprobe", "-v", "quiet", "-print_format", "json", "-show_entries",
             "format_tags=artist,title,album", str(path)],
            capture_output=True, text=True, timeout=30,
        ).stdout
        tags = {k.lower(): v for k, v in json.loads(out or "{}").get("format", {}).get("tags", {}).items()}
    except (subprocess.SubprocessError, json.JSONDecodeError):
        return None
    if not tags.get("title"):
        return None
    return tags.get("artist", ""), tags["title"], tags.get("album", "")


def scan_library(root: Path, cache: Path | None, jobs: int) -> list[dict]:
    cached = {}
    if cache and cache.exists():
        cached = {r["path"]: r for r in json.loads(cache.read_text())}
    files = [p for p in root.rglob("*") if p.suffix.lower() in AUDIO_EXT and not p.name.startswith(".")]
    todo = [p for p in files if str(p.relative_to(root)) not in cached]
    print(f"library: {len(files)} audio files, {len(todo)} to read", file=sys.stderr)
    with ThreadPoolExecutor(max_workers=jobs) as ex:
        for p, tags in zip(todo, ex.map(probe, todo)):
            rel = str(p.relative_to(root))
            cached[rel] = {"path": rel, "artist": tags[0] if tags else "", "title": tags[1] if tags else "",
                           "album": tags[2] if tags else ""}
    if cache:
        cache.write_text(json.dumps(list(cached.values())))
    rows = [r for r in cached.values() if r["title"]]
    for r in rows:
        r["na"], r["nt"], r["nb"] = norm(r["artist"], artist=True), norm(r["title"]), norm(r.get("album", ""))
        r["live"] = bool(LIVE.search(f"{r['title']} {r.get('album', '')} {r['path']}"))
    print(f"library: {len(cached) - len(rows)} files skipped for having no title tag", file=sys.stderr)
    return rows


def read_exportify(path: Path) -> list[dict]:
    with path.open(newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    tracks, seen = [], set()
    for r in rows:
        artist, title = first_artist(r.get("Artist Name(s)", "")), r.get("Track Name", "")
        key = (norm(artist, True), norm(title))
        if not title or key in seen:  # same song, different Spotify release
            continue
        seen.add(key)
        album = r.get("Album Name", "")
        tracks.append({"artist": artist, "title": title, "album": album,
                       "na": key[0], "nt": key[1], "nb": norm(album),
                       "live": bool(LIVE.search(f"{title} {album}"))})
    return tracks


LIVE = re.compile(r"\blive\b", re.I)


def pick(track: dict, files: list[dict]) -> dict:
    """Several copies of one song (studio, live, compilation): take the copy
    whose album tag is closest to Spotify's album, and never a live recording
    unless the Spotify track is live too."""
    return max(files, key=lambda r: (r["live"] == track["live"], ratio(r["nb"], track["nb"])))


def ratio(a: str, b: str) -> float:
    return difflib.SequenceMatcher(None, a, b).ratio()


def match(track: dict, by_artist: dict, library: list[dict], threshold: float):
    cands = by_artist.get(track["na"], [])
    exact = [r for r in cands if r["nt"] == track["nt"]]
    if exact:
        return "exact", pick(track, exact), 1.0
    close = [r for r in cands if ratio(r["nt"], track["nt"]) >= threshold]
    if close:
        top = max(ratio(r["nt"], track["nt"]) for r in close)
        best = pick(track, [r for r in close if ratio(r["nt"], track["nt"]) == top])
        return "fuzzy", best, top
    best = max(library, key=lambda r: ratio(r["nt"], track["nt"]), default=None)
    if best and ratio(best["nt"], track["nt"]) >= threshold:
        return "check", best, ratio(best["nt"], track["nt"])
    return "missing", None, 0.0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("csv", nargs="+", type=Path, help="Exportify CSV files; the file name becomes the playlist name")
    ap.add_argument("--library", required=True, type=Path, help="root of your music library (same layout you upload)")
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--threshold", type=float, default=0.85)
    ap.add_argument("--jobs", type=int, default=8)
    ap.add_argument("--cache", type=Path, help="JSON tag cache, speeds up re-runs")
    args = ap.parse_args()

    args.out.mkdir(parents=True, exist_ok=True)
    library = scan_library(args.library.expanduser(), args.cache, args.jobs)
    by_artist: dict[str, list[dict]] = {}
    for r in library:
        by_artist.setdefault(r["na"], []).append(r)

    report = ["# Exportify match report", ""]
    summary = []
    for path in args.csv:
        name = path.stem
        tracks = read_exportify(path)
        results = [(t, *match(t, by_artist, library, args.threshold)) for t in tracks]
        matched = [r for r in results if r[1] in ("exact", "fuzzy")]
        (args.out / f"{name}.m3u").write_text(
            "#EXTM3U\n" + "".join(f"{m[2]['path']}\n" for m in matched), encoding="utf-8")
        counts = {k: sum(1 for r in results if r[1] == k) for k in ("exact", "fuzzy", "check", "missing")}
        summary.append((name, len(tracks), counts))
        report += [f"## {name}", ""]
        for t, tier, lib, score in results:
            if tier == "fuzzy":
                report.append(f"- fuzzy {score:.2f}: {t['artist']} - {t['title']}  ->  `{lib['path']}`")
        for t, tier, lib, score in results:
            if tier in ("check", "missing"):
                hint = f"  (closest: {lib['artist']} - {lib['title']}, {score:.2f}; usually a different song)" if lib else ""
                report.append(f"- to acquire: {t['artist']} - {t['title']} [{t['album']}]{hint}")
        report.append("")

    table = ["| Playlist | Tracks | Exact | Fuzzy | Check | Missing |", "| --- | --- | --- | --- | --- | --- |"]
    table += [f"| {n} | {total} | {c['exact']} | {c['fuzzy']} | {c['check']} | {c['missing']} |" for n, total, c in summary]
    (args.out / "match-report.md").write_text("\n".join(report[:2] + table + [""] + report[2:]), encoding="utf-8")
    print("\n".join(table))
    print(f"wrote {len(summary)} playlists and match-report.md to {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
