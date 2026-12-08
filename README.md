# Self-hosted radio station

Build your own internet radio station from the music you own: a real station
with rotation tiers and station IDs, not a shuffle button, plus a native
iPhone app to listen to it.

## Why

Spotify's shuffle never sounds like radio. It treats every song in a playlist
the same, so a deep cut comes up as often as the biggest hit, and nothing ever
tells you what you are listening to. A real station works differently: a
short list of songs in heavy rotation, a bigger core list, occasional deep
cuts, no repeats too close together, and a station ID between songs.

This repo is everything needed to run that yourself: a guide to set up the
server, scripts to turn your Spotify playlists into rotation tiers matched to
your own files, tools to level loudness and verify station IDs on air, and an
iPhone app.

## Stack

- **AzuraCast** (Liquidsoap and Icecast in Docker) for playout and streaming
- **DigitalOcean** droplet (any Linux VPS works)
- **Tailscale** for private admin access; only ports 80 and 443 are public
- **Python 3** scripts using the AzuraCast API, plus ffmpeg
- **Exportify** CSVs to bring playlists over from Spotify
- **SwiftUI** iPhone app, iOS 17+

## What is in here

```
ios/                 SwiftUI app. Set your server in ios/RadioStation/Config.swift
server/
  scripts/
    sync-music.sh        upload the library over Tailscale, then fix ownership
    match_exportify.py   match Exportify CSVs to your files, write .m3u per tier
    setup_rotation.py    create Heavy / Medium / Light / Fringe and ID playlists
    level_loudness.py    per-track gain to -14 LUFS without compressing
    jingle_cues.py       zero fades and full cues so crossfade cannot eat IDs
    locate_bumper.py     find a station ID in a stream recording (verification)
  azuracast/rotation.example.json   tiers, weights, frequencies
  liquidsoap/          crossfade off, or an optional 0.5 s hard overlap
docs/                the setup guide
```

No audio is included. Bring your own music and make your own station IDs.

## Get started

Read the [setup guide](docs/README.md). In order: droplet, Tailscale,
AzuraCast install, firewall, upload music, build rotation playlists, add
station IDs, build and install the app.

## License

[MIT](LICENSE)
