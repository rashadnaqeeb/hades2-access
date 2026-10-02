#!/bin/bash
# Builds the mod and deploys it where the game loads it, for development.
# Run from Git Bash.
#
# The proxy DLL (the loader) goes in the game's Ship folder as winmm.dll,
# where Windows finds it before the system's copy. Everything else (the
# native core, the Lua and string tables, Prism) goes in a Hades2Access
# folder in the game's install folder, beside Ship.
#
# Machine-local paths come from .env at the repo root: PRISM_DLL (prism.dll
# to install) and, if the game is not in Steam's default library, HADES2_DIR.
# This is a development deploy: it builds the dev server in. Player builds
# must not.
set -euo pipefail

repo="$(cd "$(dirname "$0")/../.." && pwd)"
if [ -f "$repo/.env" ]; then
	set -a
	. "$repo/.env"
	set +a
fi
game="${HADES2_DIR:-/c/Program Files (x86)/Steam/steamapps/common/Hades II}"
ship="$game/Ship"
dest="$game/Hades2Access"
if [ ! -f "$ship/Hades2.exe" ]; then
	echo "Hades II not found at $game; set HADES2_DIR in .env" >&2
	exit 1
fi

# A running game keeps its DLL open, so it cannot be overwritten, but it can
# be renamed: the old copy moves aside, the new one takes effect at the next
# launch, and moved-aside copies are deleted once nothing holds them.
install_file() {
	rm -f "$2".old-* 2>/dev/null || true
	if [ -f "$2" ]; then
		mv -f "$2" "$2.old-$(date +%s)"
	fi
	cp "$1" "$2"
}

# Mirrors a folder.
install_dir() {
	rm -rf "$2"
	cp -R "$1" "$2"
}

# Built from inside native/ so cargo reads native/.cargo/config.toml, which
# picks the linker that can make the proxy's forwarded exports.
(cd "$repo/native" && cargo build --release --features devserver -p hades2access-windows -p hades2access-core)
mkdir -p "$dest/prism-plugins"
install_file "$repo/native/target/release/winmm.dll" "$ship/winmm.dll"
install_file "$repo/native/target/release/hades2access_core.dll" "$dest/hades2access_core.dll"
install_dir "$repo/lua" "$dest/lua"
install_dir "$repo/locale" "$dest/locale"

if [ -n "${PRISM_DLL:-}" ]; then
	install_file "$PRISM_DLL" "$dest/prism.dll"
elif [ ! -f "$dest/prism.dll" ]; then
	echo "warning: PRISM_DLL is not set in .env and no Prism is installed; speech is disabled" >&2
fi

# The dev server only starts when this marker exists, and the game keeps
# updating while unfocused only when it exists.
touch "$dest/devserver.enable"

echo "deployed to $ship/winmm.dll and $dest"
