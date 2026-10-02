#!/bin/bash
# Copies the game's whole save folder to a timestamped backup, so test
# sessions that change game state can always be undone. Run it from Git Bash
# while the game is closed. Backups go to the Hades2Access folder in the
# game's install folder, under save-backups.
#
# To restore: quit the game, then copy the files from a backup folder back
# into %USERPROFILE%\Saved Games\Hades II.
set -euo pipefail

repo="$(cd "$(dirname "$0")/../.." && pwd)"
if [ -f "$repo/.env" ]; then
	set -a
	. "$repo/.env"
	set +a
fi
game="${HADES2_DIR:-/c/Program Files (x86)/Steam/steamapps/common/Hades II}"
saves="$USERPROFILE/Saved Games/Hades II"
backups="$game/Hades2Access/save-backups"

if tasklist //FI "IMAGENAME eq Hades2.exe" | grep -qi "Hades2.exe"; then
	echo "the game is running; quit it first so the saves are not mid-write" >&2
	exit 1
fi
dest="$backups/$(date '+%Y-%m-%d_%H%M%S')"
mkdir -p "$dest"
cp -Rp "$saves/." "$dest/"
echo "backed up to $dest"
