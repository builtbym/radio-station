#!/usr/bin/env python3
"""Find a station ID (bumper) inside a recording of your stream.

This is a verification tool. Station IDs that AzuraCast plays as jingles leave
no trace in now-playing or song history, so the way to prove one aired, and to
check how it sounded, is to record the stream and look for it.

How it works: both files are decoded with ffmpeg to mono, reduced to an RMS
loudness envelope (one value every --hop seconds, in dB), and the bumper's
envelope is slid across the recording's. At each offset the Pearson
correlation of the two envelopes is computed; the best offsets are reported.
A candidate must also pass a level check: across the bumper's audible frames
the recording should differ from the source by a near-constant gain (median
deviation under --max-spread dB). Shape alone is not enough for very short
IDs, which can resemble a stretch of a song by chance.
Envelopes ignore phase and are robust to MP3 re-encoding, resampling and gain
changes, which is why this works on an off-air recording where a sample-level
cross-correlation would not.

For the best match it also reports:
  gain   level of the aired bumper relative to the source file, in dB
         (should be close to the amplify/gain you set on it; MP3 encoding of
         the recording alone moved this by about 0.4 dB in testing)
  head   extra level in the first --head seconds compared with the body.
         Near 0 means the bumper opened clean. Several dB means something
         was playing on top of its opening (an outgoing song's fade or
         crossfade window "stepping on" it).

Usage:
  locate_bumper.py recording.mp3 station-id.mp3
  locate_bumper.py recording.mp3 ids/*.mp3 --top 3

Needs: Python 3.9+, numpy, ffmpeg on PATH.
"""
from __future__ import annotations

import argparse
import subprocess
import sys

import numpy as np

RATE = 8000  # envelopes do not need more bandwidth than this
FLOOR_DB = -80.0


def decode(path: str) -> np.ndarray:
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
        capture_output=True, check=True,
    ).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def envelope(x: np.ndarray, hop: float) -> np.ndarray:
    n = int(RATE * hop)
    frames = len(x) // n
    if frames == 0:
        return np.array([])
    rms = np.sqrt(np.mean(x[: frames * n].reshape(frames, n) ** 2, axis=1))
    return np.maximum(20 * np.log10(np.maximum(rms, 1e-12)), FLOOR_DB)


def sliding_pearson(hay: np.ndarray, needle: np.ndarray) -> np.ndarray:
    """Pearson r of needle against every window of hay, via FFT."""
    m = len(needle)
    nd = needle - needle.mean()
    nd_norm = np.sqrt(np.sum(nd ** 2))
    size = 1 << int(np.ceil(np.log2(len(hay) + m)))
    num = np.fft.irfft(np.fft.rfft(hay, size) * np.conj(np.fft.rfft(nd, size)), size)[: len(hay) - m + 1]
    c1 = np.concatenate([[0.0], np.cumsum(hay)])
    c2 = np.concatenate([[0.0], np.cumsum(hay ** 2)])
    s1 = c1[m:] - c1[:-m]
    s2 = c2[m:] - c2[:-m]
    var = np.maximum(s2 - s1 ** 2 / m, 0.0)
    den = np.sqrt(var) * nd_norm
    with np.errstate(invalid="ignore", divide="ignore"):
        r = np.where(den > 1e-9, num / den, 0.0)
    return r


def peaks(r: np.ndarray, top: int, min_gap: int) -> list[int]:
    order = np.argsort(r)[::-1]
    chosen: list[int] = []
    for i in order:
        if all(abs(i - j) >= min_gap for j in chosen):
            chosen.append(int(i))
        if len(chosen) == top:
            break
    return chosen


def residual_db(rec_env: np.ndarray, b_env: np.ndarray, i: int) -> float:
    """Spread, in dB, of (recording minus bumper) across the bumper's audible
    frames. A real airing differs from the source by one roughly constant gain,
    so the spread is small. A chance match of a similar shape is not."""
    seg = rec_env[i: i + len(b_env)]
    audible = b_env > b_env.max() - 30
    d = seg[audible] - b_env[audible]
    return float(np.median(np.abs(d - np.median(d)))) if len(d) else 99.0


def power_db(x: np.ndarray) -> float:
    return float(10 * np.log10(max(np.mean(x ** 2), 1e-12))) if len(x) else FLOOR_DB


def describe(rec: np.ndarray, bump: np.ndarray, offset_s: float, head_s: float) -> tuple[float, float]:
    start = int(offset_s * RATE)
    seg = rec[start: start + len(bump)]
    bump = bump[: len(seg)]
    h = int(head_s * RATE)
    body_slice = slice(h, len(seg))
    gain = power_db(seg[body_slice]) - power_db(bump[body_slice])
    head_extra = (power_db(seg[:h]) - power_db(bump[:h])) - gain
    return gain, head_extra


def fmt_time(s: float) -> str:
    return f"{int(s // 60)}:{s % 60:06.3f}"


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("recording")
    ap.add_argument("bumpers", nargs="+")
    ap.add_argument("--hop", type=float, default=0.01, help="envelope step in seconds (default 0.01)")
    ap.add_argument("--top", type=int, default=1, help="how many candidate positions to report per bumper")
    ap.add_argument("--min-r", type=float, default=0.6, help="correlation below this is reported as not found")
    ap.add_argument("--max-spread", type=float, default=2.0,
                    help="median level deviation in dB above which a match is rejected (default 2.0)")
    ap.add_argument("--head", type=float, default=0.3, help="seconds treated as the bumper's opening")
    args = ap.parse_args()

    rec = decode(args.recording)
    rec_env = envelope(rec, args.hop)
    print(f"recording: {args.recording}  {len(rec) / RATE:.1f}s")
    found_any = False
    for path in args.bumpers:
        bump = decode(path)
        b_env = envelope(bump, args.hop)
        if len(b_env) < 10 or len(b_env) > len(rec_env):
            print(f"  {path}: skipped (too short, or longer than the recording)")
            continue
        r = sliding_pearson(rec_env, b_env)
        for i in peaks(r, args.top, min_gap=len(b_env)):
            offset = i * args.hop
            spread = residual_db(rec_env, b_env, i)
            if r[i] < args.min_r or spread > args.max_spread:
                print(f"  {path}: not found (best r={r[i]:.2f}, spread {spread:.1f} dB, at {fmt_time(offset)})")
                continue
            found_any = True
            gain, head = describe(rec, bump, offset, args.head)
            print(f"  {path}: at {fmt_time(offset)}  r={r[i]:.2f}  spread={spread:.1f} dB  gain={gain:+.1f} dB  "
                  f"head={head:+.1f} dB over body")
    return 0 if found_any else 1


if __name__ == "__main__":
    sys.exit(main())
