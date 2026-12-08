# 3. Install AzuraCast

Follow AzuraCast's own Docker instructions
(<https://www.azuracast.com/docs/getting-started/installation/docker/>). On the
droplet, over Tailscale SSH:

```bash
mkdir -p /var/azuracast && cd /var/azuracast
curl -fsSL https://raw.githubusercontent.com/AzuraCast/AzuraCast/main/docker.sh > docker.sh
chmod a+x docker.sh
./docker.sh install
```

The installer installs Docker if needed and asks a few questions; the
defaults are fine. When it finishes, open `http://<droplet public IP>` in a
browser, create the admin account and your first station. Note the station's
**short name**: it is `YOUR_STATION` in this guide, and it appears in the
stream URL `/listen/YOUR_STATION/radio.mp3`.

**HTTPS.** Set the station's base URL to `https://YOUR_SERVER` and enable
AzuraCast's built-in Let's Encrypt support (see AzuraCast's SSL/TLS docs).
It renews with the HTTP-01 challenge, so **port 80 must stay open** for the
life of the server, not just for the first certificate.

Two things that look broken and are not:

- **Changing a station setting does not always reach the running services.**
  The base URL, crossfade and similar settings are written into Icecast and
  Liquidsoap config files only when the station or its backend restarts.
  `POST /api/station/1/restart` regenerates everything (and briefly drops
  listeners); `POST /api/station/1/backend/restart` reloads only Liquidsoap.
- **Do not hand out the `.m3u` link Icecast generates.** It contains Icecast's
  internal port (8000), which you close in step 4. Share
  `https://YOUR_SERVER/listen/YOUR_STATION/radio.mp3` or the public player page
  instead.

**API key.** Create one in the API Keys section of your account page. Every
script in `server/scripts` reads it from the environment:

```bash
export AZURACAST_URL=https://YOUR_SERVER
export AZURACAST_API_KEY=YOUR_API_KEY
```

Always call the API by hostname, never by IP: the certificate only covers the
hostname.

**Running AzuraCast's command line.** The console lives inside the container:

```bash
docker exec --user azuracast azuracast azuracast_cli <command>
```

**Check:**

```bash
curl -s https://YOUR_SERVER/api/nowplaying/1 | head -c 300
```
