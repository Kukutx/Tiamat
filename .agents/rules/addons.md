---
path: "addons/**"
---

# Vendored addons (`addons/**`)

## P0

- Third-party addon code stays under the root `addons/`, shared by every game through the links `node tools/link.js` creates; game-owned code stays under its `games/<id>/game/`. `tiamat/tiamat.json` names the addons every game links and the ones each module needs; a game's `game.json` can add more. An addon's editor-only files stay out of a game's exported packs through the export filters `ADDON_EXPORT_EXCLUDES` in `tools/lib/project.js` gives it, which `node tools/link.js` writes into each preset of every game that links it; a new addon with editor files gets its filters there. Do not mix gameplay-specific logic into a vendored addon unless it fixes a verified upstream compatibility bug, and say so in the change.
- The approved infrastructure addons are **Dialogue Manager 4.2.0** for authored branching dialogue and **GUT 9.7.1** for tests.
- Addon sources stay byte-for-byte close to upstream, including whitespace an upstream release carries. Do not reformat, lint or "clean up" files under `addons/`.
- `.github/workflows/addon-freshness.yml` and `tools/check_addon_updates.js` compare the vendored versions with upstream stable tags every week. They may open or update a maintenance issue; they never replace vendored addon code. Upgrade an addon explicitly, isolate a major migration behind a clean Git baseline, and run the full validation and export suite.

## P1

- Dialogue Manager 4 uses cues (`first_cue`, `cues`) and the `dialogue` translation context for authored lines and responses.
- Release exports intentionally exclude only the addon's editor and debugger assets, components, views and plugin tooling. Its runtime compiler, settings, default balloon, runtime l10n, test-scene dependency and the required `nodes/` runtime controls stay in the pack unless the upstream runtime dependencies are audited again; `tools/verify_export_contents.js` lists what must and must not be present.
- GUT is a test-only addon and is excluded from every release pack.
- Dialogue Manager 4.2.0 is vendored unchanged. Its `get_line()` sets the resource on a copy of the line data (upstream's fix of the cycle that Tiamat used to patch), so a dialogue that ran does not hold itself and stay loaded until exit; `test_dialogue_balloon.gd` guards it. Since 4.2.0 the addon seeds its own randomizer from the clock; Tiamat's dialogues do not use it.

## Verification

- `node tools/check_addon_updates.js` reports the installed and the newest stable upstream version of each addon.
- After an addon change: `node tools/validate.js`, then `node tools/export.js --all` for every game and preset.
