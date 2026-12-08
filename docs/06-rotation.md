# 6. Build the rotation playlists

Shuffle plays everything equally. Radio does not: a small set of songs plays
often, a large set plays sometimes, and a few deep cuts turn up rarely. This
setup uses four tiers:

| Playlist | Type | Setting | Role |
| --- | --- | --- | --- |
| Heavy | standard | weight 3 | the hits; small list, played often |
| Medium | standard | weight 6 | the core of the station |
| Light | standard | weight 4 | familiar but less frequent |
| Fringe | once every N songs | e.g. every 4 songs | deep cuts, on a fixed count |

**How weights really work.** Weight is per *playlist*, not per song, and only
standard playlists compete on weight. With Heavy 3, Medium 6, Light 4 the
weighted pool is 13, so Heavy gets 3/13 = 23% of song picks. If Heavy holds 16
songs and Medium 225, a Heavy song is about seven times as likely as a Medium
song on any pick, which works out to 3 to 5 plays a day each. That is real
heavy rotation. If it is too much, lower Heavy's weight or grow the list; the
number to watch is weight divided by song count.

**Duplicate prevention.** Each music playlist has "Avoid Duplicate
Artists/Titles" (`avoid_duplicates`) on. The station's
`duplicate_prevention_time_range` (minutes, default 120) is how far back it
looks for the same track, title or artist. A longer window spaces repeats,
but with a small Heavy list it will fight the scheduler rather than fix the
ratio.

## Build the lists from Spotify

1. Make one Spotify playlist per tier (Heavy, Medium, Light, Fringe).
2. Export each to CSV with [Exportify](https://exportify.net). Name the files
   after the tier: `Heavy.csv` and so on.
3. Match them against your library:

   ```bash
   server/scripts/match_exportify.py --library ~/Music/YOUR_LIBRARY --out out \
     --cache out/tags.json Heavy.csv Medium.csv Light.csv Fringe.csv
   ```

   Point `--library` at the same folder you upload, so the `.m3u` paths are
   relative to the station's media root. The script reads tags with ffprobe,
   normalizes both sides, and writes `out/Heavy.m3u` etc. plus
   `out/match-report.md` listing what you do not own yet.

   Where you own the same song more than once (studio album, live album,
   greatest hits), it takes the copy whose album tag is closest to Spotify's
   and avoids a live recording unless Spotify's track is live too.

   Title-only matches under a different artist are listed as "check", not
   added: in testing they were usually a different song with the same title.

## Create the playlists

```bash
cp server/azuracast/rotation.example.json rotation.json   # edit weights, Fringe frequency
server/scripts/setup_rotation.py rotation.json --m3u-dir out            # dry run
server/scripts/setup_rotation.py rotation.json --m3u-dir out --apply
```

It creates or updates each playlist, imports its `.m3u` (AzuraCast replies
"N of N files were successfully matched"; a lower first number means paths
did not line up), and sets the duplicate window by sending back the station's
**whole** `backend_config` with one key changed.

Importing adds to a playlist. To rebuild one from scratch, empty it in
AzuraCast first.

Then reload Liquidsoap so station-level settings apply:

```bash
curl -X POST -H "X-API-Key: $AZURACAST_API_KEY" https://YOUR_SERVER/api/station/1/backend/restart
```

Disable AzuraCast's empty `default` playlist if you are not using it.

**Check:** after an hour, count plays per playlist in the song history
(`GET /api/station/1/history`) and compare with the shares you expect.
