# Handoff from the Windows PC (2026-10-02)

For the Claude session on the Mac. Read this, act on "To do on the Mac", then delete this file in a commit. Everything below is also recorded in `docs/spikes.md` (W1 to W8) and `CLAUDE.md`; this file only points at it.

## Getting these commits onto the Mac

This repo was copied to an external drive because GitHub login failed on the Windows PC; nothing was pushed. Do not copy the working tree over the Mac repo: the Windows checkout used CRLF line endings, so a file copy would show every file as changed. Pull the commits from the drive copy into the existing Mac repo instead:

    git pull /Volumes/<drive>/hades2-access main

Then push to GitHub from the Mac as usual.

## What happened

The Windows spikes are done, on a real Windows 11 PC with game build 25481925 (the W0 build). All Windows-specific native pieces passed: W1 (proxy DLL), W2 (tick, Lua gate, dev server, bridge reinstall after a save load), W3 (speech, through JAWS), W5 (keyboard and gamepad: seeing, swallowing, injecting), W6 (C++ menus, with the same reading gaps as S8), W8 (the chime through the game's FMOD, heard panning left and right). W4 and W7 were skipped by the user's decision: they run only game Lua, which is identical on both platforms. The user does not intend to use the Windows PC again; development continues on the Mac.

## What changed in shared code (check these on the Mac)

- `native/core/src/speech.rs`: speech now runs on one dedicated thread that loads Prism and makes every call; callers queue lines. On Windows, calling the JAWS backend from the game's main thread after setting it up on another thread crashed the game. On the Mac, output used to run on the main thread, so **recheck S5 (VoiceOver speech) on the Mac.** This is the only change that alters Mac behavior.
- `native/core/src/log.rs`: `set_main_thread` and a real `is_main_thread` on Windows; the Mac path is unchanged.
- `native/core/src/paths.rs`: `mod_install_dir` on Windows is `<game>\Hades2Access`; the Mac path is unchanged.
- `native/core/src/input.rs`: new `key_held_override` for Windows' `GetKeyState` (the game never actually called it); unused on the Mac.
- `native/macos`: `src/lib.rs` now starts with `#![cfg(target_os = "macos")]` and `build.rs` only emits its link argument for macOS, so the whole workspace builds on Windows. No Mac behavior change.
- `native/Cargo.toml`: the new `windows` crate is a workspace member. It compiles to nothing on the Mac. `Cargo.lock` gained the `pdb` crate (Windows-only dependency).
- `native/.cargo/config.toml`: sets the linker for the `x86_64-pc-windows-msvc` target only (rust-lld, because MSVC's link.exe will not make the proxy's forwarded exports). No effect on Mac builds.

## To do on the Mac

1. Pull the commits as above.
2. Run `scripts/macos/deploy.sh` and recheck S5: the mod still speaks through VoiceOver (for example, the main menu focus is spoken). Record the result under S5 in `docs/spikes.md`.
3. Lint, now including the Windows target (see `CLAUDE.md`): `cargo clippy --release --features devserver` and `cargo clippy --target x86_64-pc-windows-msvc --features devserver` in `native/`, with and without the feature.
4. Delete this file and commit.
5. Phase 1 is next (`docs/architecture.md`).

## Left on the Windows PC (only matters if it is ever used again)

The mod is still installed there (`Ship\winmm.dll` and the `Hades2Access` folder in the game folder; deleting `winmm.dll` uninstalls it), the game's music is muted in `GlobalSettingsWin.sjson`, and one save backup is in `Hades2Access\save-backups`. `CLAUDE.md` describes each.
