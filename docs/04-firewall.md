# 4. Lock down the firewall

The public internet needs exactly two ports: **80** (Let's Encrypt renewals
and the redirect to HTTPS) and **443** (the web UI, API and stream). Everything
else, SSH included, goes over Tailscale, which connects outbound and needs no
inbound port.

**Use the provider's cloud firewall, not only `ufw`.** Docker writes its own
iptables rules for published ports and those bypass `ufw`, so a `ufw deny 8000`
on the droplet does not actually close AzuraCast's Icecast port. A firewall
in front of the droplet (DigitalOcean Cloud Firewalls, or your provider's
equivalent) is applied before traffic reaches Docker.

With DigitalOcean's `doctl`:

```bash
doctl compute firewall create --name radio \
  --inbound-rules "protocol:tcp,ports:80,address:0.0.0.0/0,address:::/0 protocol:tcp,ports:443,address:0.0.0.0/0,address:::/0" \
  --outbound-rules "protocol:tcp,ports:all,address:0.0.0.0/0,address:::/0 protocol:udp,ports:all,address:0.0.0.0/0,address:::/0 protocol:icmp,address:0.0.0.0/0,address:::/0" \
  --droplet-ids <droplet id>
```

There is deliberately no rule for port 22. Confirm SSH over Tailscale works
(step 2) before applying this. If you ever lock yourself out, the provider's
browser console still works.

**Check**, from a machine NOT on your tailnet (a phone on cellular works):

```bash
curl -sI http://YOUR_SERVER | head -1          # 301/307 redirect to https
curl -sI https://YOUR_SERVER | head -1         # 200 or 302
nc -vz -w 5 YOUR_SERVER 22                     # should time out
nc -vz -w 5 YOUR_SERVER 8000                   # should time out
```
