Perform a full codebase audit of Hades 2 Access.

## Your role
You are auditing the whole codebase, not a diff. Focus on architectural health, the project's rules in CLAUDE.md, abstraction quality and long-term maintainability. Report findings; change nothing unless asked.

## Instructions
1. Read CLAUDE.md and the latest entries of docs/devlog.md.
2. Read every file under `native/`, `lua/`, `locale/en/`, `tests/` and `scripts/` (skip `scripts/spikes/` except to note dead snippets).
3. Run the checks below, then analyze each area and report.

## Checks to run
- `scripts/test.sh`: every Lua test passes.
- In `native/`: `cargo clippy --release --features devserver`, `cargo clippy --release`, and both again with `--target x86_64-pc-windows-msvc`. All must be warning-free. Do not suppress warnings with `#[allow]`; report the underlying issue.

## Audit areas

### Layers and hot reload
- Native code provides capabilities; Lua owns behavior. Flag game behavior or wording decided in Rust (the C++ menu reader in `native/core/src/menus.rs` is a known spike leftover; note its state).
- The loader (`native/loader`, `native/macos`, `native/windows`) must stay minimal: hooks, symbol lookup, core loading, the dev socket. Flag logic there that could live in the core, since loader changes need a relaunch.
- Every core thread or persistent effect must stop in the core's shutdown. Flag any thread, hook or handle a reload would leave running (a missed one shows up as doubled speech or audio).
- The Lua host must stay small and idempotent. Flag module state kept in the host, and module code that keeps native functions instead of looking them up (`mod/native.lua`).
- Module dispose must undo everything the module set up outside itself (swallowed keys, wraps' handlers, game state it changed).
- Pure modules under `lua/core/` must not touch the game or native layer; flag any that do.

### Game access rules
- Native code enters Lua only through the gate in `native/core/src/lua.rs`, on the main-thread tick; flag other Lua C API use outside bridge functions.
- Read game state live; flag cached game objects or graph nodes kept across frames (hold an id, resolve when used).
- Activate game elements through the game's own handlers, with their sounds and guards.
- Functions that wait must run inside the game's `thread(...)`.
- Every entry point isolated with `xpcall` and a logged traceback.

### Localization and Message
- Every string the mod speaks comes from `locale/<lang>/<table>.json` by key; debug output is the only exception. Scan for English literals passed to `speech.say`, `message.raw`, `native.speak` or `Hades2AccessNative.speak`.
- Game text passes through (`message.game`, or `message.raw` of text read from the game), never re-translated.
- Resolve-then-compose: flag `:resolve()` results glued into new strings or messages; compose with `message.join` and variables. `resolve()` belongs only where text is spoken or logged.
- Cross-check keys used in code against `locale/en/*.json`: missing keys and keys no longer used.
- Lua patterns over text: flag `%s`, `%a`, `%w`, `%c`, `%p`, `%u`, `%l` (locale-dependent; `%s` corrupted UTF-8 on macOS). Use explicit byte classes.

### Speech and input
- Speech does not interrupt by default; flag `interrupt = true` outside focus moves and immediate key feedback.
- Every player-facing key is a registered action (`mod/input.lua`) with a bindings setting; flag raw key handling elsewhere.
- Every live chord must be swallowed so a key never does both the mod's and the game's thing.

### Code reuse and complexity
- Duplicated logic across files, especially across the macOS and Windows entry layers.
- Files over about 300 lines, functions over about 50 lines, deep nesting, many parameters.
- Abstractions with one user, or indirection that adds nothing.

### Long-term concerns
- Engine offsets and symbol names: list each with where it is used and which game version it was checked against.
- Windows-specific code changed since it was last tested on Windows (see the devlog).
- TODO comments, temporary debug logging, commented-out code, leftover spike code.
- Never ship content derived from Supergiant's files: flag committed data extracted from the game.

## Output format

### Summary
- Critical issues: count (rule violations or architecture problems that will cause bugs)
- Improvements: count
- Notes: count

### Findings, grouped by severity
For each: the area, the files, what is wrong, why it matters, and a concrete suggestion. Use plain lists, no tables.
