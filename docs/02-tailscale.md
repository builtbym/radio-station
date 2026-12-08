# 2. Put it on Tailscale

Tailscale gives the droplet a private address that only your own devices can
reach. After this step you administer the server (SSH, file sync) over
Tailscale, and in step 4 you close SSH to the public internet entirely.
Listeners never need Tailscale: the stream and the app use the public
HTTPS hostname.

On the droplet:

```bash
curl -fsSL https://tailscale.com/install.sh | sh
tailscale up
```

`tailscale up` prints a login URL; open it and approve the machine into your
tailnet. Install Tailscale on your own computer too and sign in to the same
tailnet.

Consider disabling key expiry for this machine in the Tailscale admin
console, or it will drop off the tailnet when its key expires and you will be
locked out of SSH until you use the provider's web console.

**Check**, from your computer:

```bash
tailscale status                                   # lists the droplet
ssh -i ~/.ssh/YOUR_SSH_KEY root@YOUR_TAILSCALE_HOST uname -a
```

Do not continue to the firewall step until SSH over Tailscale works.
