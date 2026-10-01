#!/bin/bash
# Talks to the mod's dev server in the running game (development builds only).
#
#   scripts/dev.sh health        frame count, without touching the game
#   scripts/dev.sh log           the mod's log
#   scripts/dev.sh eval 'lua'    run Lua in the game; prints output and results
#   scripts/dev.sh eval -        read the Lua from standard input
set -euo pipefail

server="http://127.0.0.1:8790"
case "${1:-}" in
	health) curl -sS -m 5 "$server/health" ;;
	log) curl -sS -m 5 "$server/log" ;;
	eval)
		if [ "${2:-}" = "-" ]; then
			curl -sS -m 30 -X POST --data-binary @- "$server/eval"
		else
			curl -sS -m 30 -X POST --data-binary "${2:?Lua source required}" "$server/eval"
		fi
		;;
	*)
		echo "usage: $0 health | log | eval 'lua' | eval -" >&2
		exit 2
		;;
esac
