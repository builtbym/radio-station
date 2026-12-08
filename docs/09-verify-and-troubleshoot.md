# 9. Verify and troubleshoot

## Prove it from the logs, not the UI

The station's Liquidsoap log is the ground truth for what aired:

```
/var/lib/docker/volumes/azuracast_station_data/_data/YOUR_STATION/config/liquidsoap.log
```

- Every track, jingles included, is logged with its decoded file path.
- Queued tracks carry an `annotate:` line with their per-track settings, e.g.
  `liq_amplify="-3.7 dB"`. A setting changed after a track was queued shows
  up from its next airing.
- The generated config is `liquidsoap.liq` in the same folder. Check
  `default_fade`, `default_cross` and `enable_crossfade` there, and compare
  its age with the running process (`ps -o etime -C liquidsoap` inside the
  container): a process older than your change is running the old config.

## Things that look broken and are not

| Symptom | Cause |
| --- | --- |
| A station ID never appears in history | jingle mode hides it on purpose; grep the log |
| A saved setting has no effect | Liquidsoap reloads only on backend restart |
| Crossfade method "Disabled" still overlaps songs | duration must also be 0 |
| Worker crash-loops with "Could not acknowledge redis message" | someone ran `azuracast:queue:process` by hand; stop it and it recovers |
| Songs gap noticeably after turning crossfade off | many files have up to a few seconds of silence at the start and end, which the crossfade window used to hide; fix with per-track cue points |
| Files vanish from playlists after a sync | a folder arrived unreadable; see the `--chmod` note in step 5 |
| App shows offline against a healthy station | a decode failure, not the network; see step 8 |

## A changed Liquidsoap config must not be the first test

If the generated config does not start, the stream goes down. Saving custom
Liquidsoap code through AzuraCast verifies it and rejects a broken config, but
stores it first: after an error, clear the section before the next restart.
