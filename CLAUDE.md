# Hades 2 Access

Screen-reader accessibility mod for Hades II, for blind players on macOS (native arm64) and Windows. The framework plan, the facts about the game it rests on, and the roadmap are in `docs/architecture.md`; the proofs of concept and what each one taught us are in `docs/spikes.md`. Read both before starting work.

## Where the project is

- Every Mac spike (S1 to S10) has passed, and so has W0, the read-only inspection of the Windows build. The remaining Windows spikes (W1 to W8 in `docs/spikes.md`) come next, on a real Windows PC, tested together in two sittings as that file describes; Phase 1 starts after them.
- `native/core` is shared and compiles for both platforms; `native/macos` is the Mac entry layer. The Windows entry layer (`native/windows`) is created in spike W1.
- The spike code in `native/` is the first version of the real thing. Exploratory Lua used to set up and check spikes is in `scripts/spikes/`, ready to rerun on Windows.

## Paths

- `recon/out/` (gitignored): symbol tables, the engine's Lua API name list, markup token counts, and the FMOD event list, dumped from the Mac binary of version 1.143476. `recon/out/windows/` holds W0's copies of the Windows binaries and PDB with their import, export and public-symbol dumps. Regenerate either from the game files; never commit them.
- `reference/` (gitignored): Hell2Modding and its base, the Hades II Lua fork, ModUtil, ENVY, the mod template, and two other mods' sources. `scripts/fetch-reference.sh` recreates it at the commits the docs were written against.
- Sibling projects, on the Mac: `~/Documents/wotr-access` is the structural model (speech, UI graph, screens, dev server); `~/Documents/voiceunder` is the Hades 1 mod and the engine-technique model, including a working Windows injection for Hades 1. They may not exist on another machine.

### Mac

- Game install: `~/Library/Application Support/Steam/steamapps/common/Hades II/Hades II.app/Contents`. Game Lua is plain text in `Resources/Content/Scripts`; localized text is in `Resources/Content/Game/Text/<lang>/*.sjson`.
- Game log, saves and settings: `~/Library/Application Support/Supergiant Games/Hades II/`. The mod's logs are written there too: `hades2access.log` (in-game) and `hades2access-launcher.log`.
- Mod install directory: `~/Library/Application Support/Hades2Access/`. It holds the native library, `libprism.dylib`, the `prism-plugins` folder, and the dev server marker `devserver.enable`. The game cannot read anything under `~/Documents`, so nothing it loads may live in the repo.

### Windows

Found in spike W0 (details in `docs/spikes.md`); record each new answer here.

- Game install: `C:\Program Files (x86)\Steam\steamapps\common\Hades II`. Steam's public branch runs `Ship\Hades2.exe`, with `Hades2.pdb` beside it; the `Release` and `Debug` folders belong to test branches. Game Lua and text are under `Content`, as on Mac.
- Game log, saves and settings: `%USERPROFILE%\Saved Games\Hades II` (`Hades II.log`, `Profile1.sav`, settings in `GlobalSettingsWin.sjson`).
- Mod install directory: decided in W1.
- The Windows 11 VM on the Mac has Hades II installed but cannot run it (no DirectX 12 adapter); it is fine for read-only inspection, with LLVM's tools in `C:\Program Files\LLVM\bin`. Running tests needs a real Windows PC.

## Development workflow

### Mac

- One-time setup: copy `.env.example` to `.env` and point `PRISM_DYLIB` at a universal `libprism.dylib`. In Steam, set Hades II's launch options to `<repo>/scripts/macos/Hades2Access.app %command%`, using the repo's absolute path.
- Build and install: `scripts/macos/deploy.sh`. It builds with the dev server, installs everything into the install directory, and is safe to run while the game is running; the new library takes effect at the next launch.
- Testing uses the user's own save in slot 1, which has nearly everything unlocked (a copy in another slot did not work out). It was backed up once, to `~/Library/Application Support/Hades2Access/save-backups/2026-10-01_221810`; do not keep making backups. Restore it (copy that folder's files back into the save folder, with the game closed) only when development is done or if something breaks, and ask the user first. `scripts/macos/backup-saves.sh` makes a new backup if the user asks for one.
- The game's music is muted for testing so the user can hear menu sounds: `MusicVolume = 0.0` was added to `GlobalSettingsmacOS.sjson` in the game data folder, with the game closed. Remove that line when development is done.

### Windows

To be written during W1: one-time setup (Rust with the `x86_64-pc-windows-msvc` target and the MSVC build tools, Prism's `prism.dll`), build and install, and how the game is launched with the mod. Before testing with a save, back it up once and record where, as on Mac. If the music drowns out menu sounds, mute it the same way, in the Windows settings file.

### Both platforms

- The user launches the game from Steam. Claude does not launch or quit the game.
- Claude sets up test situations through the dev server with the game's own functions (opening screens, spawning loot, starting runs), because the user cannot reach most screens from memory. Say what is now on screen and which keys to press. `scripts/spikes/` has ready-made setups.
- Drive the running game with `scripts/dev.sh health`, `scripts/dev.sh log`, and `scripts/dev.sh eval 'lua'` (or `eval -` for standard input). Eval waits for the Lua gate, so it answers once the game is not loading. `dev.sh` is a bash script that uses curl; on Windows, run it from Git Bash.
- Lint: `cargo clippy --release --features devserver` in `native/`; keep it free of warnings, with and without the feature. On a Mac, also check the shared crate for Windows: `cargo clippy -p hades2access-core --target x86_64-pc-windows-msvc --features devserver`.

## Rules

- No Hell2Modding: our own native host on both platforms, no dependency on or coexistence design for it, unless something proves impossible without it. Its source is kept only as a record of Windows offsets and symbol names.
- Native code provides capabilities; Lua owns behavior.
- Native code enters Lua only through the gate in `native/core/src/lua.rs`, from the main-thread tick. The only other Lua C API use is inside bridge functions, on the state Lua called them with.
- Hook the game as lightly as possible, in this order of preference: Lua-side wraps, then the platform's way of replacing methods or imported functions (Objective-C method replacement and dyld interposing on Mac), then virtual-table patches. Inline code patching is a last resort; it is untested on Mac.
- Speech does not interrupt by default; focus moves and immediate key feedback interrupt.
- Every string the mod speaks comes from the mod's locale tables; game text is passed through, never re-translated.
- Read game state live at speak time; never cache it.
- Activate game elements through the game's own handlers, with their sounds and guards.
- Never ship content derived from Supergiant's files; generate it on the player's machine.
- Record every spike's result, pass or fail, in `docs/spikes.md`.
