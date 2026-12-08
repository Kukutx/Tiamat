---
path: tools/**
---

# Tools (`tools/**`)

## P0

- Tool scripts use Node; do not add Python, PowerShell or scripts in another language under `tools/`.
- Every tool is one plain Node 26 script run as `node tools/<name>.js [options]`. There is no tool registry, no package-manager wrapper and no categories; one capability has one script, and no historical alias or second entry point (a wrapper script, a package `scripts` entry or a `bin`) is kept for it. `tools/web_smoke/` is the only tool with its own `tools/web_smoke/package.json`, and it is run as `npm run --prefix tools/web_smoke smoke:web -- [--game <id>]`.
- Know the largest side effect of a tool before running it, from its source: none, a local write (generated output, the game links, the import cache, a game's version, the legal bundle) or an external write (GitHub issues, releases, tags, uploads). There is no read-only switch, so a read-only task runs only a tool, with only the options, whose source confirms that it writes nothing the task must not change; do not understate a side effect in order to run something inside a read-only task.
- Build output, structured reports, logs, temporary JSON, screenshots and diagnostic output go to `build/<id>/`, `dist/<id>/` and `artifacts/<id>/` at the repository root (per game), which are all Git-ignored; do not put a temporary report in the root of `tools/` and do not commit one.
- `build/`, `dist/` and `artifacts/` are a **fully disposable temporary and evidence area** and may be deleted whole; no unique fact that a build, a release, signing or the running game needs in order to keep working may exist only there. Long-lived non-sensitive identity and configuration belongs in tracked files (`.godot-version`, `tiamat/tiamat.json`, each game's `game.json`, `project.godot` and `export_presets.cfg`); long-lived keys, signing material and credentials belong in the protected repository or environment secret store and never in the repository. A report from a bootstrap step means "to be moved" until it is promoted, and does not become a second source of truth.
- Exported builds, packages, manifests and checksums, smoke logs, screenshots, browser diagnostics, test reports and old candidate or status snapshots are evidence that can be rebuilt or read back, and by default are not promoted to tracked sources or secrets. When the user explicitly wants a long-term local copy, it goes to a Git-ignored location, and neither the running game nor the release tools may depend on it.
- A tool that touches GitHub issues, releases, tags, repository settings or uploads defaults to read-only or a dry run; a write needs an explicit target, an explicit action and the user's authorization.
- A tool does not print secret values; arguments, logs, reports and error output mask tokens, passwords, secrets, private keys and similar sensitive values.

## P1

- A tool that acts on one game resolves it through `tools/lib/games.js` (`--game <id>`, else `TIAMAT_GAME`, else the only registered game) and reads that game's facts (name, version, presets, modules, addons) from its files; no tool names a particular game. Repository-wide steps run once, not once per game.
- Tools run the same on Windows and Linux. Child processes are started only through `tools/lib/common.js` (`run`, `runGodotStep`, `git`, `npmCommand`), which owns process running, the detection of Godot error lines and the one place where a shell is used (`npmCommand`, because npm is a `.cmd` shim on Windows); do not build a `cmd.exe` line yourself and do not pass `shell: true` anywhere else. A tool that needs a secret takes it from the environment and writes it to no argument, log or report.
- Human-readable output is plain console text; errors are raised with `fail` or `ToolError` and a script body runs inside `main` from `tools/lib/common.js`, without adding a colour or logging dependency. Paths, file reads and writes, Git calls and downloads reuse `tools/lib/common.js` first; deterministic ZIP and tar.gz writing and reading reuse `tools/lib/archive.js`.
- A tool reads its options with `parseToolArgs` from `tools/lib/common.js` as the first thing its entry does, so an unknown option fails in one line and `--help` answers before anything runs; the help is the comment that opens the file (before or after its imports) and the option list, so that comment says what the tool does. A tool that can write outside the generated directories, delete, reset, publish or change external configuration provides a preview or dry run or an explicit confirmation gate.
- Output meant for automation stays machine-readable; status, hints for people and debug information are not mixed into the data that a caller parses, and a failure ends with a non-zero exit code and a message on the error stream.
- A tool entry validates its input, gives a clear error, sets a timeout or an interruptible boundary for a long task, and cleans up the temporary resources it created.
- There is no cleanup tool. Generated output is cleared by deleting `build/`, `dist/` and `artifacts/`, and `node tools/validate.js --clean-import` is the path that removes a game's `.godot/` import cache; do not add a second cleanup entry and do not let a tool delete outside these places.

## Documents and commands

- `docs/RELEASE.md`
- `docs/ENGINE_UPGRADES.md`

```
node tools/link.js [--game <id>]...
node tools/new_game.js --id <id> --name "<Game Name>" [--description "<One line>"] [--modules <module>[,<module>...]] [--starter <starter>] | --starters
node tools/new_module.js --id <id> [--requires <module>[,<module>...]]
node tools/add_content.js --game <id> <file>... | --missing
node tools/new_content.js --game <id> --kind <kind> --id <id> [--set <field>=<value>]... | --kinds
node tools/validate.js [--game <id>]... [--no-repository] [--no-games] [--no-scaffolds] [--skip-soak] [--skip-import] [--clean-import] [--godot-bin <path>]
node tools/validate.js --scaffold <name>... [--skip-soak] [--godot-bin <path>]
node tools/validate.js --test <script> [--unit <name>] [--game <id>]... [--skip-import]
node tools/validate.js --seeds <seeds> [--frames <n>] [--jobs <n>] [--game <id>]... [--scaffold <name>]... [--skip-import] [--godot-bin <path>]
node tools/validate_rules.js --strict [--report]
node --test "tools/*.test.js"
node tools/check_layers.js
node tools/check_code.js
node tools/check_assets.js [--game <id>]... [--fix]
node tools/check_localization.js [--game <id>]...
node tools/generate_reference.js [--check]
node tools/export.js [--game <id> | --all] [--preset "Windows Desktop"|Linux|macOS|Android|Web] [--skip-validation] [--allow-engine-drift]
node tools/smoke_export.js [--game <id>] [--target Windows|Linux|macOS|Android|Web]... [--from-package]
node tools/screenshot.js [--game <id>] [--phone | --pad xbox|playstation|nintendo] [--pages] [--title] [--use] [--places] [--size <WxH>[,<WxH>...]] [--locale <locale>] [--seconds <n>] [--out <dir>]
node tools/release_readiness.js [--game <id>]
node tools/package_release.js [--game <id>]
node tools/generate_release_manifest.js [--game <id>]
node tools/sync_licensed_assets.js [--game <id>]
node tools/update_engine_baseline.js --version <x.y.z>
node tools/update_game_version.js [--game <id>] --version <semver>
node tools/check_addon_updates.js
node tools/subset_font.js --source <NotoSansSC-Regular.ttf> --replace [--dry-run]
node tools/subset_font.js --source <font> --output games/<id>/game/fonts/<name>.woff2 [--game <id>] [--replace] [--dry-run]
npm run --prefix tools/web_smoke smoke:web -- [--game <id>]
```
