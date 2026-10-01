#!/bin/bash
# Copies the game's whole save folder to a timestamped backup, so test
# sessions that change game state can always be undone. Run it while the game
# is closed. Backups go to ~/Library/Application Support/Hades2Access/save-backups.
#
# To restore: quit the game, then copy the files from a backup folder back
# into ~/Library/Application Support/Supergiant Games/Hades II/.
set -euo pipefail

saves="$HOME/Library/Application Support/Supergiant Games/Hades II"
backups="$HOME/Library/Application Support/Hades2Access/save-backups"

if pgrep -q "Hades II"; then
	echo "the game is running; quit it first so the saves are not mid-write" >&2
	exit 1
fi
dest="$backups/$(date '+%Y-%m-%d_%H%M%S')"
mkdir -p "$dest"
cp -Rp "$saves/." "$dest/"
echo "backed up to $dest"
