#!/bin/bash
# Talks to the mod's dev server in the running game (development builds only).
#
#   scripts/dev.sh health        frame count and core state, without touching the game
#   scripts/dev.sh log           the mod's log
#   scripts/dev.sh eval 'lua'    run Lua in the game; prints output and results
#   scripts/dev.sh eval -        read the Lua from standard input
#   scripts/dev.sh reload        deploy, then reload what changed (native core, Lua host, module)
#   scripts/dev.sh reload force  the same, reloading the Lua module even if unchanged
#   scripts/dev.sh module        the Lua host and module state
#   scripts/dev.sh speech [N]    what the mod spoke, from line N on
#   scripts/dev.sh input         recent key and gamepad events
#   scripts/dev.sh action ID     perform a mod action as its key would (speech.repeat)
#   scripts/dev.sh setting [PATH [JSON]]          list settings, show one, or set one
#   scripts/dev.sh gui           the open screens and the focused screen's graph
#   scripts/dev.sh world         the teleport list's things in the room, by column
#   scripts/dev.sh teleport ID   teleport to one of them as choosing it would
#   scripts/dev.sh swallow 'k1 k13:2 b11 a0'     hide keys (k<code>[:<mods>]), buttons, axes ('' clears)
#   scripts/dev.sh press-key "1 4000"            hold a key (S) for the game, milliseconds optional
#   scripts/dev.sh press-button "0 500"          hold a gamepad button, milliseconds optional
#   scripts/dev.sh screenshot [FILE]             capture the game's window (Mac), 1400 pixels wide
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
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
	reload)
		case "$(uname -s)" in
			Darwin) "$repo/scripts/macos/deploy.sh" >/dev/null 2>&1 ;;
			*) "$repo/scripts/windows/deploy.sh" >/dev/null 2>&1 ;;
		esac
		curl -sS -m 60 -X POST --data-binary "${2:-}" "$server/reload"
		;;
	module) curl -sS -m 30 "$server/module" ;;
	speech) curl -sS -m 5 "$server/speech?since=${2:-0}" ;;
	input) curl -sS -m 5 "$server/input" ;;
	action) curl -sS -m 30 -X POST --data-binary "${2:?action id required}" "$server/input" ;;
	setting)
		printf "return Hades2AccessHost.dev('setting', [==[%s]==])" "${2:-}${3:+ $3}" |
			curl -sS -m 30 -X POST --data-binary @- "$server/eval"
		;;
	gui)
		printf "return Hades2AccessHost.dev('gui')" | curl -sS -m 30 -X POST --data-binary @- "$server/eval"
		;;
	world)
		printf "return Hades2AccessHost.dev('world')" | curl -sS -m 30 -X POST --data-binary @- "$server/eval"
		;;
	teleport)
		printf "return Hades2AccessHost.dev('teleport', [==[%s]==])" "${2:?thing id required}" |
			curl -sS -m 30 -X POST --data-binary @- "$server/eval"
		;;
	swallow) curl -sS -m 5 -X POST --data-binary "${2:-}" "$server/input/swallow" ;;
	press-key | press-button)
		curl -sS -m 5 -X POST --data-binary "${2:-}" "$server/input/$1"
		;;
	screenshot)
		file="${2:-/tmp/hades2access-screenshot.png}"
		window="$(swift "$repo/scripts/macos/game-window.swift")"
		screencapture -x -o -l"$window" "$file"
		sips -Z 1400 "$file" >/dev/null
		echo "$file"
		;;
	*)
		echo "usage: $0 health | log | eval 'lua' | eval - | reload [force] | module | speech [N] | input | action ID | setting [PATH [JSON]] | gui | world | teleport ID | swallow SPEC | press-key | press-button | screenshot [FILE]" >&2
		exit 2
		;;
esac
