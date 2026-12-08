# 1. Create the droplet

AzuraCast runs in Docker and wants a dedicated machine. A DigitalOcean droplet
works well; any Linux VPS does.

**Size.** 2 GB RAM is AzuraCast's practical minimum for one station. Disk is
driven by your library: count roughly 8 to 10 MB per song at 256 kbps, plus
about 20 GB for the system and AzuraCast. A few thousand songs fit on an
80 GB disk.

**Image.** Ubuntu LTS (AzuraCast's installer supports current Ubuntu and
Debian releases).

**Authentication.** Use an SSH key, not a password. Generate a key just for
this server so it can be revoked on its own:

```bash
ssh-keygen -t ed25519 -f ~/.ssh/YOUR_SSH_KEY -C radio
```

Add the `.pub` half when you create the droplet.

**Domain.** Point an A record for `YOUR_SERVER` at the droplet's public IP.
You need a real hostname for HTTPS; the iPhone app refuses plain HTTP.

**Check:**

```bash
ssh -i ~/.ssh/YOUR_SSH_KEY root@<droplet public IP> uname -a
dig +short YOUR_SERVER     # prints the droplet's public IP
```
