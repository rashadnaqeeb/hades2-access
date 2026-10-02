#!/bin/bash
# Runs the Lua unit tests (tests/*_test.lua) under stock Lua 5.2, the
# game's Lua version. The interpreter is built once from the official
# source into target/lua52 (gitignored). The game's own Lua fork cannot run
# outside the game: it points internal objects at the game's addresses.
#
#   scripts/test.sh                 every test file
#   scripts/test.sh tests/text_test.lua ...    the given files
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
lua="$repo/target/lua52"
version=5.2.4
sha256=b9e2e4aad6789b3b63a056d442f7b39f0ecfca3ae0f1fc0ae4e9614401b69f4b

if [ ! -x "$lua" ]; then
	build="$repo/target/lua-build"
	rm -rf "$build"
	mkdir -p "$build"
	curl -sSfL -o "$build/lua.tar.gz" "https://www.lua.org/ftp/lua-$version.tar.gz"
	echo "$sha256  $build/lua.tar.gz" | shasum -a 256 -c - >/dev/null
	tar xzf "$build/lua.tar.gz" -C "$build"
	(cd "$build/lua-$version/src" && cc -O2 -std=gnu99 -DLUA_COMPAT_ALL -DLUA_USE_POSIX -w \
		$(ls *.c | grep -v luac.c) -o "$lua" -lm)
	rm -rf "$build"
fi

cd "$repo"
if [ $# -eq 0 ]; then
	set -- tests/*_test.lua
fi
exec "$lua" tests/run.lua "$@"
