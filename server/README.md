# Server scripts

Run these from your own computer, not the server. They talk to AzuraCast over
its HTTPS API, except `sync-music.sh`, which uses rsync and ssh over Tailscale.

```bash
export AZURACAST_URL=https://YOUR_SERVER
export AZURACAST_API_KEY=YOUR_API_KEY
pip install -r requirements.txt     # numpy, only for locate_bumper.py
```

Every script that changes the station is a **dry run unless you pass
`--apply`**. Read the dry-run output first.

| Script | Changes the station? | Needs |
| --- | --- | --- |
| `sync-music.sh` | yes (files) | rsync, ssh |
| `match_exportify.py` | no, writes .m3u files locally | ffprobe |
| `setup_rotation.py` | with `--apply` | API key |
| `level_loudness.py` | `apply --apply` only | ffmpeg, API key |
| `jingle_cues.py` | with `--apply` | API key, optional ffprobe |
| `locate_bumper.py` | no | ffmpeg, numpy |

## How these were tested

- `match_exportify.py` was run against four real Exportify CSVs (616 tracks)
  and a 5,000-file library, and its output compared with hand-built playlists.
- `locate_bumper.py` was tested on recordings made by mixing a station ID into
  music at known positions: it found 20 s and 1.8 s IDs at the exact offset,
  flagged a song playing over an ID's opening, and reported "not found" for
  recordings that contained no ID.
- `level_loudness.py`'s measurement and gain formula were checked against
  values measured by hand.
- `setup_rotation.py`, `jingle_cues.py` and `level_loudness.py apply` use field
  names checked against AzuraCast's published API spec, but this public
  version has not been run against a live station. Use the dry run.
