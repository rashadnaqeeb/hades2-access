#!/bin/bash
# Builds the mod and deploys it where the game can load it, for development:
# the loader (libhades2access.dylib), the native core
# (libhades2access_core.dylib), and the Lua and string tables (lua/, locale/).
#
# The game cannot read anything under ~/Documents: macOS privacy protection
# blocks it, and dyld aborts the launch. So everything the game loads lives in
# ~/Library/Application Support/Hades2Access instead. The launcher app stays
# in the repo; Steam's launch option points at it (see CLAUDE.md).
#
# Machine-local paths come from .env at the repo root (see .env.example).
# This is a development deploy: it builds the dev server in. Player builds
# must not.
set -euo pipefail

repo="$(cd "$(dirname "$0")/../.." && pwd)"
dest="$HOME/Library/Application Support/Hades2Access"
if [ -f "$repo/.env" ]; then
	set -a
	. "$repo/.env"
	set +a
fi

# Copy then rename, so a running game keeps its mapped copy intact; writing
# over a loaded dylib in place invalidates its code signature and kills it.
# (The game runs the core from its own copy, so the core could be written in
# place, but the loader cannot.)
install_file() {
	cp "$1" "$2.new"
	mv -f "$2.new" "$2"
}

# Mirrors a folder: a new copy is built beside the old one and swapped in.
install_dir() {
	rm -rf "$2.new"
	cp -R "$1" "$2.new"
	rm -rf "$2"
	mv "$2.new" "$2"
}

cargo build --release --features devserver --manifest-path "$repo/native/Cargo.toml"
mkdir -p "$dest/prism-plugins"
install_file "$repo/native/target/release/libhades2access.dylib" "$dest/libhades2access.dylib"
install_file "$repo/native/target/release/libhades2access_core.dylib" "$dest/libhades2access_core.dylib"
install_dir "$repo/lua" "$dest/lua"
install_dir "$repo/locale" "$dest/locale"

if [ -n "${PRISM_DYLIB:-}" ]; then
	install_file "$PRISM_DYLIB" "$dest/libprism.dylib"
elif [ ! -f "$dest/libprism.dylib" ]; then
	echo "warning: PRISM_DYLIB is not set in .env and no Prism is installed; speech is disabled" >&2
fi

# The dev server only starts when this marker exists, and the launcher keeps
# the game updating while unfocused only when it exists.
touch "$dest/devserver.enable"

# Signatures are generated, not committed.
codesign --force --sign - "$repo/scripts/macos/Hades2Access.app" 2>/dev/null

echo "deployed to $dest; scripts/dev.sh reload applies it to a running game"
