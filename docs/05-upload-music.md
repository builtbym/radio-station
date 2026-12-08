# 5. Upload your music

Use your own files: `.mp3` and `.m4a`. Apple Music subscription downloads
(`.m4p`) are DRM-locked and cannot be broadcast.

Edit the four values at the top of
[`server/scripts/sync-music.sh`](../server/scripts/sync-music.sh), then:

```bash
server/scripts/sync-music.sh --dry-run    # see what would move
server/scripts/sync-music.sh
```

It rsyncs over Tailscale into the station's media folder,
`/var/lib/docker/volumes/azuracast_station_data/_data/YOUR_STATION/media/`, and
then runs `chown -R 1000:1000` on it.

**Why the chown is not optional.** rsync sets file owners from your machine on
every file it touches, not only the ones it copies. AzuraCast runs as uid
1000. Skip the chown and indexing fails in ways that look unrelated.

**Why `--chmod=D755,F644`.** A folder that is private on your computer (mode
0700) arrives private. AzuraCast's media check cannot list it, sees an empty
folder, concludes the files were deleted, and **removes their database rows,
taking them out of every playlist**. Forcing readable modes prevents that.

**Tags matter.** AzuraCast shows artist, title and album from the file tags,
and the playlist matcher in step 6 matches on tags, not file names. Fix tags
before you upload.

**Indexing.** AzuraCast notices new files on a schedule. To index now:

```bash
docker exec --user azuracast azuracast azuracast_cli azuracast:sync:task check_media
```

Do not run `azuracast:queue:process` by hand. The built-in worker already
consumes that queue; a second consumer makes both fail and the worker
crash-loops, which looks like broken Redis and is not.

**Optional: even out loudness.** Most libraries span 20 dB or more between
quiet 1970s masters and loud modern ones. Rather than a compressor on the
whole stream, give each track a gain:

```bash
server/scripts/level_loudness.py measure --library ~/Music/YOUR_LIBRARY --out gains.csv
server/scripts/level_loudness.py apply gains.csv            # dry run
server/scripts/level_loudness.py apply gains.csv --apply
```

Target is -14 LUFS with a -1 dBTP ceiling. The ceiling only ever limits a
boost; it never turns a quiet track down further (the script explains the
trap). Liquidsoap applies the gain at playout, so no file changes. A gain
written to a track already queued takes effect from its next airing.

**Check:** the file count in AzuraCast's Music Files page matches your library,
and

```bash
curl -s -H "X-API-Key: $AZURACAST_API_KEY" https://YOUR_SERVER/api/station/1/files | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))'
```
