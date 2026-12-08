#!/usr/bin/env bash
# Upload your music library to the AzuraCast station's media folder, then fix
# ownership. Run from your own computer. Extra arguments go to rsync, so
# `sync-music.sh --dry-run` shows what would move.
#
# Edit the four values below.
set -euo pipefail

LOCAL_MUSIC="$HOME/Music/YOUR_LIBRARY/"          # trailing slash: copy the contents
SERVER="root@YOUR_SERVER"                         # Tailscale name or IP of the droplet
SSH_KEY="$HOME/.ssh/YOUR_SSH_KEY"
MEDIA="/var/lib/docker/volumes/azuracast_station_data/_data/YOUR_STATION/media/"

SSH="ssh -i $SSH_KEY -o IdentitiesOnly=yes -o ServerAliveInterval=30"

# --chmod forces readable modes on the server. Without it a folder that is
# private on your machine (mode 0700) arrives private, AzuraCast cannot list
# it, concludes the files were deleted, and removes them from every playlist.
# Remove --iconv if your rsync is the macOS system one (it lacks the option);
# it fixes accented file names when syncing from macOS with Homebrew rsync.
rsync -rtv --partial --prune-empty-dirs --stats --human-readable \
  --chmod=D755,F644 \
  --exclude='.*' --include='*/' \
  --include='*.mp3' --include='*.m4a' --include='*.MP3' --include='*.M4A' \
  --exclude='*' \
  -e "$SSH" "$@" \
  "$LOCAL_MUSIC" "$SERVER:$MEDIA"

# Always. rsync sets owners from your machine; AzuraCast runs as uid 1000 and
# must own the whole media tree or indexing breaks in confusing ways.
$SSH "$SERVER" "chown -R 1000:1000 '$MEDIA'"

echo "Synced. AzuraCast indexes new files on its own schedule; see docs/05-upload-music.md to force it."
