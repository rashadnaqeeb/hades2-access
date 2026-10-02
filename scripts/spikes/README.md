# Spike test setups

Lua snippets that set up and check the proofs of concept recorded in `docs/devlog.md`, sent to the running game with `scripts/dev.sh eval - < scripts/spikes/<file>.lua`. They are test tooling, not mod code: each one is a starting point for repeating a spike on another platform or build. Object ids (doors, the Crossroads exit) are for game version 1.143476; look them up again if a snippet fails.

- `focus-listener.lua` (S6): speaks each focus move on Lua screens.
- `start-run.lua` (S6, S9): from the Crossroads, starts an Underworld run as the exit door does.
- `spawn-boon.lua` (S6): drops a Zeus boon beside the player.
- `open-inventory.lua` (S6): opens the inventory screen.
- `teleport.lua` (S9): defines `Hades2AccessSpike.teleport_verified(id)`, which lands beside a usable target and checks it became the active use target; `usable.lua` lists the usable objects in the room.
- `beacon.lua` (S10): repeats a game sound and the mod's chime at an object, alternating, so the two can be compared by ear; set `Hades2AccessSpike.beacon_target` first.
- `listener.lua` (S10): samples the audio listener's offset from the player for 20 seconds; read the result with `return table.concat(Hades2AccessSpike.samples, " | ")`.

Functions that wait (`wait`, screen openers, door use) must run inside `thread`, and the dev server's eval returns before they finish.
