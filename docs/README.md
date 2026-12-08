# Setup guide

Do these in order. Each step ends with a check, so you know it worked before
moving on.

1. [Create the droplet](01-droplet.md)
2. [Put it on Tailscale](02-tailscale.md)
3. [Install AzuraCast](03-install-azuracast.md)
4. [Lock down the firewall](04-firewall.md)
5. [Upload your music](05-upload-music.md)
6. [Build the rotation playlists](06-rotation.md)
7. [Add station IDs](07-station-ids.md)
8. [Build and install the iPhone app](08-ios-app.md)
9. [Verify and troubleshoot](09-verify-and-troubleshoot.md)

Placeholders used throughout:

| Placeholder | Meaning |
| --- | --- |
| `YOUR_SERVER` | the public hostname of your station, e.g. `radio.example.com` |
| `YOUR_TAILSCALE_HOST` | the droplet's name or 100.x address on your tailnet |
| `YOUR_STATION` | the station's short name in AzuraCast (used in stream URLs and paths) |
| `YOUR_API_KEY` | an AzuraCast API key |
| `YOUR_SSH_KEY` | the private key you use for the droplet |
