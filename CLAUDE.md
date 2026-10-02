# Hades 2 Access

Screen-reader accessibility mod for Hades II, for blind players on macOS (native arm64) and Windows. The framework plan, the facts about the game it rests on, and the roadmap are in `docs/architecture.md`; the proofs of concept and what each one taught us are in `docs/spikes.md`. Read both before starting work.

## Paths

- Game install (Mac): `~/Library/Application Support/Steam/steamapps/common/Hades II/Hades II.app/Contents`. Game Lua is plain text in `Resources/Content/Scripts`; localized text is in `Resources/Content/Game/Text/<lang>/*.sjson`.
- Game log, saves and settings (Mac): `~/Library/Application Support/Supergiant Games/Hades II/`. The mod's logs are written there too: `hades2access.log` (in-game) and `hades2access-launcher.log`.
- Mod install directory (Mac): `~/Library/Application Support/Hades2Access/`. It holds the native library, `libprism.dylib`, the `prism-plugins` folder, and the dev server marker `devserver.enable`. The game cannot read anything under `~/Documents`, so nothing it loads may live in the repo.
- `recon/out/` (gitignored): symbol tables, the engine's Lua API name list, markup token counts, and the FMOD event list, dumped from the Mac binary of version 1.143476.
- `reference/` (gitignored): Hell2Modding and its base, the Hades II Lua fork, ModUtil, ENVY, and the mod template.
- Sibling projects: `~/Documents/wotr-access` is the structural model (speech, UI graph, screens, dev server); `~/Documents/voiceunder` is the Hades 1 mod and the engine-technique model.

## Development workflow (Mac)

- One-time setup: copy `.env.example` to `.env` and point `PRISM_DYLIB` at a universal `libprism.dylib`. In Steam, set Hades II's launch options to `<repo>/scripts/macos/Hades2Access.app %command%`, using the repo's absolute path.
- Build and install: `scripts/macos/deploy.sh`. It builds with the dev server, installs everything into the install directory, and is safe to run while the game is running; the new library takes effect at the next launch.
- The user launches the game from Steam. Claude does not launch or quit the game.
- Testing uses the user's own save in slot 1, which has nearly everything unlocked (a copy in another slot did not work out). It was backed up once, to `~/Library/Application Support/Hades2Access/save-backups/2026-10-01_221810`; do not keep making backups. Restore it (copy that folder's files back into the save folder, with the game closed) only when development is done or if something breaks, and ask the user first. `scripts/macos/backup-saves.sh` makes a new backup if the user asks for one.
- The game's music is muted for testing so the user can hear menu sounds: `MusicVolume = 0.0` was added to `GlobalSettingsmacOS.sjson` in the game data folder, with the game closed. Remove that line when development is done.
- Claude sets up test situations through the dev server with the game's own functions (opening screens, spawning loot, starting runs), because the user cannot reach most screens from memory. Say what is now on screen and which keys to press.
- Drive the running game with `scripts/dev.sh health`, `scripts/dev.sh log`, and `scripts/dev.sh eval 'lua'` (or `eval -` for standard input). Eval waits for the Lua gate, so it answers once the game is not loading.
- Lint: `cargo clippy --release --features devserver` in `native/`; keep it free of warnings, with and without the feature.

## Rules

- Mac first. No Windows work of any kind, including read-only inspection or using the Windows VM, until every Mac spike in `docs/spikes.md` has passed.
- No Hell2Modding: our own native host on both platforms, no dependency on or coexistence design for it, unless something proves impossible without it. Its source is kept only as a record of Windows offsets and symbol names.
- Native code provides capabilities; Lua owns behavior.
- Native code enters Lua only through the gate in `native/core/src/lua.rs`, from the main-thread tick. The only other Lua C API use is inside bridge functions, on the state Lua called them with.
- No code patching on Mac unless spike S8 proves it safe: prefer Lua-side wraps, Objective-C method replacement, dyld interposing of imported functions, and virtual-table patches, in that order.
- Speech does not interrupt by default; focus moves and immediate key feedback interrupt.
- Every string the mod speaks comes from the mod's locale tables; game text is passed through, never re-translated.
- Read game state live at speak time; never cache it.
- Activate game elements through the game's own handlers, with their sounds and guards.
- Never ship content derived from Supergiant's files; generate it on the player's machine.
- Record every spike's result, pass or fail, in `docs/spikes.md`.
