#!/bin/bash
# Talks to the mod's dev server in the running game (development builds only).
#
#   scripts/dev.sh health        frame count, without touching the game
#   scripts/dev.sh log           the mod's log
#   scripts/dev.sh eval 'lua'    run Lua in the game; prints output and results
#   scripts/dev.sh eval -        read the Lua from standard input
#   scripts/dev.sh input         recent key and gamepad events
#   scripts/dev.sh swallow-keys '123 124 125 126'    hide keys from the game ('' clears)
#   scripts/dev.sh swallow-buttons '11 12 13 14'     hide gamepad buttons
#   scripts/dev.sh swallow-axes '0 1'                hide gamepad axes
#   scripts/dev.sh press-key "1 4000"                hold a key (S) for the game, milliseconds optional
#   scripts/dev.sh press-button "0 500"              hold a gamepad button, milliseconds optional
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
	input) curl -sS -m 5 "$server/input" ;;
	swallow-keys | swallow-buttons | swallow-axes | press-key | press-button)
		curl -sS -m 5 -X POST --data-binary "${2:-}" "$server/input/$1"
		;;
	*)
		echo "usage: $0 health | log | eval 'lua' | eval - | input | swallow-keys | swallow-buttons | swallow-axes | press-key | press-button" >&2
		exit 2
		;;
esac
