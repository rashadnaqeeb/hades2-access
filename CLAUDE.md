# Hades 2 Access

Screen-reader accessibility mod for Hades II, for blind players on macOS (native arm64) and Windows. The framework plan, the facts about the game it rests on, and the roadmap are in `docs/architecture.md`; the proofs of concept and what each one taught us are in `docs/spikes.md`. Read both before starting work.

## Where the project is

- Every Mac spike (S1 to S10) and every Windows spike (W0 to W8, with W4 and W7 skipped as not Windows-specific) has passed; results are in `docs/spikes.md`. Phase 1 comes next, developed on the Mac. One shared change still needs checking on the Mac: speech now runs on its own thread (W3), so recheck S5.
- `native/core` is shared and compiles for both platforms; `native/macos` is the Mac entry layer and `native/windows` the Windows one. Each entry crate compiles to nothing on the other platform, so the whole workspace builds everywhere. The Windows entry layer passed W1 to W8.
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
- Mod install directory: `Hades2Access` in the game's install folder, beside `Ship` (W1). It holds `prism.dll`, the `prism-plugins` folder, the dev server marker `devserver.enable`, the `disable-<piece>` switches, and `save-backups`. The proxy DLL itself is `Ship\winmm.dll`; deleting it uninstalls the mod.
- The Windows 11 VM on the Mac has Hades II installed but cannot run it (no DirectX 12 adapter); it is fine for read-only inspection, with LLVM's tools in `C:\Program Files\LLVM\bin`. Running tests needs a real Windows PC.

## Development workflow

### Mac

- One-time setup: copy `.env.example` to `.env` and point `PRISM_DYLIB` at a universal `libprism.dylib`. In Steam, set Hades II's launch options to `<repo>/scripts/macos/Hades2Access.app %command%`, using the repo's absolute path.
- Build and install: `scripts/macos/deploy.sh`. It builds with the dev server, installs everything into the install directory, and is safe to run while the game is running; the new library takes effect at the next launch.
- Testing uses the user's own save in slot 1, which has nearly everything unlocked (a copy in another slot did not work out). It was backed up once, to `~/Library/Application Support/Hades2Access/save-backups/2026-10-01_221810`; do not keep making backups. Restore it (copy that folder's files back into the save folder, with the game closed) only when development is done or if something breaks, and ask the user first. `scripts/macos/backup-saves.sh` makes a new backup if the user asks for one.
- The game's music is muted for testing so the user can hear menu sounds: `MusicVolume = 0.0` was added to `GlobalSettingsmacOS.sjson` in the game data folder, with the game closed. Remove that line when development is done.

### Windows

- One-time setup: Rust with the `x86_64-pc-windows-msvc` target and the Visual Studio build tools. Linking uses the `rust-lld` that ships with Rust (set in `native/.cargo/config.toml`, which cargo reads only when run inside `native/`), because MSVC's `link.exe` will not make the proxy's forwarded exports. Prism: copy `prism.dll` (0.18.1 or later) into the install directory, or set `PRISM_DLL` in `.env` for deploy to copy.
- Build and install: `scripts/windows/deploy.sh`, from Git Bash. It builds with the dev server and installs `Ship\winmm.dll` and the install directory. It is safe to run while the game is running: the loaded DLL is renamed aside and the new one takes effect at the next launch.
- Launch: from Steam as usual, with no launch options. When the dev server marker exists, the dev build adds `/RequireFocusToUpdate=false` to the arguments the game reads (the C runtime's `argv`).
- Turning a piece off: create `disable-tick`, `disable-input`, `disable-menus`, `disable-audio` or `disable-speech` in the install directory and relaunch.
- Saves: backed up once, at the main menu before the save was first loaded, to `<game>\Hades2Access\save-backups\2026-10-02_131332`; do not keep making backups. Restore it (copy its files back into the save folder, with the game closed) only if something breaks, and ask the user first. `scripts/windows/backup-saves.sh` makes a new backup, with the game closed, if the user asks for one.
- This PC is only for the one-off Windows spikes; development continues on the Mac (user decision, 2026-10-02). Test only what is Windows-specific: the native pieces, not the Lua-side spikes, which run the same game scripts on both platforms.
- The game's music is muted for testing: `MusicVolume = 0.0` in `GlobalSettingsWin.sjson`, set with the game closed. Turn it back up when development is done.
- The screen reader on this PC is JAWS, so W3 speaks through JAWS first.

### Both platforms

- The user launches the game from Steam. Claude does not launch or quit the game.
- Claude sets up test situations through the dev server with the game's own functions (opening screens, spawning loot, starting runs), because the user cannot reach most screens from memory. Say what is now on screen and which keys to press. `scripts/spikes/` has ready-made setups.
- Drive the running game with `scripts/dev.sh health`, `scripts/dev.sh log`, and `scripts/dev.sh eval 'lua'` (or `eval -` for standard input). Eval waits for the Lua gate, so it answers once the game is not loading. `dev.sh` is a bash script that uses curl; on Windows, run it from Git Bash.
- Lint: `cargo clippy --release --features devserver` in `native/`; keep it free of warnings, with and without the feature. Also check the other platform's target: on a Mac, `cargo clippy --target x86_64-pc-windows-msvc --features devserver`; on Windows, `cargo clippy --target aarch64-apple-darwin --features devserver` (after `rustup target add aarch64-apple-darwin`).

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
