# 7. Add station IDs

Station IDs (liners, sweepers, bumpers) are short produced clips that say the
station's name between songs. Make your own; this repo ships none.

## Two playlists, not one

`play_per_songs` is set per playlist, and one frequency does not suit both a
2 second liner and a 20 second produced piece. Split them:

| Playlist | Contents | Type | Every |
| --- | --- | --- | --- |
| Station IDs | clips under ~6 s | once every N songs, jingle mode | 3 songs |
| Station IDs Long | 7 to 20 s pieces | once every N songs, jingle mode | 10 songs |

Both are in `rotation.example.json` with `is_jingle: true`. Put the files in
their own folder (e.g. `Station IDs/`) in the media library; if that folder
is outside the one `sync-music.sh` uploads, sync it separately, then chown.

## Jingle mode hides them from history

`is_jingle` stops AzuraCast from updating now-playing metadata, so the
listener keeps seeing the previous song. It also means **an ID that aired
leaves no trace in now-playing or song history**. Do not conclude it failed.
Prove it from Liquidsoap's log, which records every decoded file:

```bash
grep 'Station IDs/' /var/lib/docker/volumes/azuracast_station_data/_data/YOUR_STATION/config/liquidsoap.log | tail
```

## Keep the crossfade off your IDs

AzuraCast's station-wide crossfade applies to jingles too. A 2 s fade in, 2 s
fade out and 3 s overlap swallow a short ID whole. Two fixes, use both:

1. Give each ID explicit zero fades and full-length cues:

   ```bash
   server/scripts/jingle_cues.py --local ~/Music/YOUR_LIBRARY            # dry run
   server/scripts/jingle_cues.py --local ~/Music/YOUR_LIBRARY --apply
   ```

   If a file's extra metadata holds only a gain, AzuraCast sends no cue or fade
   data for it at all, so per-file fades are silently ignored. Setting the cue
   fields fixes that. The script keeps any gain already set.

2. The overlap *into* an ID is decided by the song that is **ending**: its
   fade-out plays over the ID's opening, and nothing set on the ID can stop
   that. Either turn the crossfade off for the whole station, or use the short
   hard overlap. Both are in
   [`server/liquidsoap/README.md`](../server/liquidsoap/README.md).

**Level.** IDs need to sit about 2 dB above the music or a song's tail masks
them. If you levelled the library to -14 LUFS, level the IDs to about -12.

## Verify on air with `locate_bumper.py`

Record a stretch of your stream that includes an ID, then:

```bash
curl -s https://YOUR_SERVER/listen/YOUR_STATION/radio.mp3 --max-time 900 -o aircheck.mp3
server/scripts/locate_bumper.py aircheck.mp3 "ids/"*.mp3
```

It finds each ID in the recording by cross-correlating RMS loudness envelopes
(shape over time, which survives MP3 encoding and gain changes), checks that
the level difference is steady across the clip so a short ID cannot match a
song by chance, and reports:

- where the ID starts in the recording
- `gain`: how loud it aired relative to the source file
- `head`: extra level in its first 0.3 s compared with its body. Near 0 dB
  means it opened clean. Several dB means a song was playing over its start.

It needs `numpy` (`pip install -r server/requirements.txt`).
