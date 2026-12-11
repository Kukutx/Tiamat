# Tiamat

Tiamat is the single repository for a family of Godot 4.x games: a shared, genre-agnostic foundation and every game built on it, side by side. A fix to the foundation reaches every game in the same commit; there is no second repository, no copied foundation and no version pin to move.

It is also where old projects come back to life: `tools/import_unity.js` brings a Unity 2D project's art, maps, animations and sounds into a game here, and the game is rewritten on the foundation (see [docs/UNITY_IMPORT.md](docs/UNITY_IMPORT.md)). MFarm is the first.

## Layout

```text
tiamat/core/        Genre-agnostic foundation services (save, content, session, rules, settings,
                      input, audio, world travel, time, randomness, stats, profile, interactions,
                      minigames, diagnostics, and the title, pause and settings menus)
tiamat/modules/     Optional gameplay modules: items, skills, combat, lifesim, npc_social, npc_ai, platformer, progression, roguelite, rts, tactics, cards
tiamat/templates/   The template tools/new_game.js creates a game from, and the starters
                      that begin one in another genre (starters/platformer: a side view;
                      starters/action: a fight seen from above; starters/tactics:
                      battles on a grid; starters/rts: battles commanded as they run;
                      starters/cards: card duels; starters/farm: a field to farm;
                      starters/roguelite: runs into a cave, on the action starter;
                      starters/village: a village to settle into)
tiamat/tiamat.json  The core's autoloads, the modules with the modules each one requires and the
                      addons and autoloads each one uses, and the addons every game links
addons/               Vendored third-party Godot addons shared by every game (Dialogue Manager, GUT)
games/<id>/           One Godot project per game: game.json, project.godot, export_presets.cfg,
                      game/ (the game's own code and data) and test/ (GUT and runtime checks)
tools/                Node tooling: links, validation, export, packaging, release checks
docs/                 Project documentation (writing a module, release, localization, audio, support,
                      engine upgrades, automation policy) and the generated reference pages
AGENTS.md, .agents/   Agent instructions: rules, skills, workflows, standards and templates
```

The registered games:

| Game | Directory | Description |
| --- | --- | --- |
| Farm1 | `games/farm1/` | The first-generation farming life-sim; see [games/farm1/README.md](games/farm1/README.md) |
| Ember Depths | `games/dungeon1/` | A dungeon delve on the core, items, skills and combat; see [games/dungeon1/README.md](games/dungeon1/README.md) |
| MFarm | `games/mfarm/` | A small farm and a seaside town through the seasons, revived from the Unity project MFarmDemo on the core alone; see [games/mfarm/README.md](games/mfarm/README.md) |
| Pocket Jianghu | `games/jianghu/` | A wuxia desktop pet and idle game: a little swordsman cultivates and roams on your desktop, on the core alone; see [games/jianghu/README.md](games/jianghu/README.md) |
| Iron Banners | `games/strategy1/` | Strategy battles on a grid in active time and in real time on an open field, on the core, damage, rts and tactics; see [games/strategy1/README.md](games/strategy1/README.md) |
| Beacon Climb | `games/platformer1/` | A short climb seen from the side: run, jump, ride and climb up a cliff to light its beacon, on the core and platformer; see [games/platformer1/README.md](games/platformer1/README.md) |

A game is registered by its `games/<id>/game.json`, which lists the foundation modules it uses (with every module they require) and any extra shared addons. Inside a game project, `res://game/` is that game's code, `res://tiamat/` the foundation and `res://addons/` the addons. Dependencies point one way: a game may use the core and its listed modules, a module may use the core and the modules it declares, and the core uses neither; `tools/check_layers.js` enforces this. See [tiamat/README.md](tiamat/README.md).

## Set up and run

A Godot project only sees files inside its own directory, so the foundation and the addons are linked into each game (junctions on Windows, symbolic links elsewhere; Git ignores them). After cloning, and after changing a game's modules:

```text
node tools/link.js
```

Then open `games/<id>/project.godot` in a stable Godot 4.x editor. The shared engine baseline is `.godot-version` (currently 4.7.2); newer stable 4.x releases are allowed locally. The tooling needs Node.js 26 (the current LTS) or newer and has no other dependency; tools use `--godot-bin <path>`, else `GODOT_BIN`, else `godot` from `PATH`. Every tool says what it does and lists its options with `--help` (`node tools/export.js --help`).

Create a new game, a small one that plays on the core and the modules it names (with every module they require; none without `--modules`), seen from above, from the side with `--starter platformer`, with a fight in it with `--starter action`, with battles on a grid with `--starter tactics`, with battles the player commands as they run with `--starter rts`, with card duels with `--starter cards`, with a field to farm with `--starter farm`, with runs into a cave on that fight with `--starter roguelite`, or with a village to settle into with `--starter village`, with:

```text
node tools/new_game.js --id <id> --name "<Game Name>" [--description "<One line>"] [--modules <module>[,<module>...]] [--starter <starter>]
node tools/new_game.js --starters
```

Start a new module, a piece of gameplay games share, with its class, catalog, test and declaration ([docs/MODULES.md](docs/MODULES.md) says what it can register):

```text
node tools/new_module.js --id <id> [--requires <module>[,<module>...]]
```

List new content files (an item, a trigger, an achievement) in the game's content pack, or with `--missing` every content file beside the pack that it does not list yet:

```text
node tools/add_content.js --game <id> <file>... | --missing
```

Write a new content entry of a kind the game can use (`--kinds` lists them) beside the game's others of its kind, with its fields, and list it in the pack; a field the entry's script does not export fails:

```text
node tools/new_content.js --game <id> --kind <kind> --id <id> [--set <field>=<value>]... | --kinds
```

## Validation and release

```text
node tools/validate.js
```

runs the repository checks once (agent rules, layer dependencies, code guardrails, what each game's exports ship (`tools/check_assets.js`: no imported file nothing exported names, which `--fix` leaves out of the exports, and no file left out that an exported file names), each game's project settings against its manifests, the reference pages, tool tests, the engine baseline and its legal bundle, the packaging self-test, and the games a new game begins as, freshly created from the template: on the core alone, with every module and from each starter) and then every game's checks (links, version, localization coverage, headless import, GUT, its runtime scripts and a main-scene boot). `--game <id>` limits the games; `--no-repository` and `--no-games` skip one half and `--no-scaffolds` the new games of the first; `--scaffold <name>` (`core`, `modules` or a starter's name) creates those new games and validates them and nothing else; `--clean-import` imports from an empty cache, `--skip-import` and `--skip-soak` skip those steps. `--test <script>` runs one GUT script and nothing else in each selected game that runs it (`node tools/validate.js --test test_save_slots --game farm1`); where a module and the game both have a script of that name it names them and takes the `res://` path of one instead. `--unit <name>` keeps only the script's tests whose names contain `<name>`. `--seeds <seeds>` sweeps: it plays each selected game's random-play soak once for each seed (`node tools/validate.js --seeds 101-120 --game farm1`, or `7,9,13`) and nothing else, `--frames <n>` plays each run that long, `--scaffold <name>` sweeps those new games too, and on Linux `--jobs <n>` runs play side by side; the log of a failed run goes to `artifacts/<id>/soak/`, with the command that plays it again.

Tools that act on one game take `--game <id>` or `TIAMAT_GAME`, which they need now that more than one game is registered:

```text
node tools/export.js [--game <id>] [--preset "<name>"]
node tools/release_readiness.js [--game <id>]
node tools/update_game_version.js [--game <id>] --version <next-semver>
node tools/screenshot.js [--game <id>] [--phone | --pad <style>] [--pages] [--title] [--use] [--places] [--size <WxH,...>] [--locale <locale>]
```

`screenshot.js` checks a layout without a device: it starts a new game in a window of each size and saves a picture of play and one of the pause menu into `artifacts/<id>/screenshots/`; `--phone` takes a wide phone, a narrow phone and a tablet, with the touch controls showing, `--pad xbox`, `playstation` or `nintendo` plays on that gamepad so its prompts show, `--pages` adds the settings with their accessibility and controls pages, and each page of the pause menu, `--title` the title screen before the game starts, `--use` each thing of the first place the player can use, with a picture of what one opens (a shop, a chest, a talk), and `--places` each other place of the game, travelled to one by one (with `--use`, its things too). It imports the game first each time, so a class added since the last import (a pull, another branch) does not fail the run. Builds go to `build/<id>/<platform>/`, packages to `dist/<id>/` and QA output to `artifacts/<id>/`. A game's version lives only in `config/version` of its `project.godot`; the engine baseline moves separately with `node tools/update_engine_baseline.js --version <x.y.z>`, which also refreshes the official Godot LICENSE/COPYRIGHT bundle.

GitHub Actions:

- `.github/workflows/ci.yml`: repository checks and per-game clean-import validation side by side, then Windows/Linux/macOS/Android/Web exports, native Windows/Linux/macOS execution, an Android package check and Chromium Web smoke, judged by one `CI result` check. A pull request that changes only some games' own directories validates only those games, and one that changes only documentation runs the repository checks alone.
- `.github/workflows/release.yml`: a `game/<id>/v<version>` tag builds that game's deterministic Windows/Linux/macOS/Android/Web packages, smokes them, writes `RELEASE_MANIFEST.json` and SHA-256 checksums and publishes a GitHub Release whose notes list that game's changes and its foundation's since its previous release.
- `.github/workflows/engine-compat.yml`: weekly validation and exports of every game against the newest stable Godot 4.x release, without moving the shared baseline.
- `.github/workflows/soak-sweep.yml`: weekly random-play sweep of every game and every new game the repository checks create, under a block of seeds no earlier sweep played (`node tools/ci.js soak-sweep`); a manual run takes its own seeds and length, and a failed run keeps its log.
- `.github/workflows/addon-freshness.yml`: weekly stable-tag comparison for the vendored addons; it maintains one reminder issue and never replaces addon code.
- `.github/workflows/security.yml`: CodeQL (workflows and the Node tools), a gitleaks secret scan of the new commits, dependency review of what a pull request adds, and a zizmor audit of the workflows, on every pull request and push to `main` and weekly. Findings appear under Security → Code scanning. `.github/dependabot.yml` keeps the pinned actions and the Web smoke's npm packages current.

See `docs/MODULES.md` (writing a module), `docs/RELEASE.md`, `docs/ENGINE_UPGRADES.md`, `docs/LOCALIZATION.md`, `docs/AUDIO.md`, `docs/SUPPORT.md` and the reference pages `docs/reference/autoloads.md`, `docs/reference/events.md`, `docs/reference/rules.md` and `docs/reference/content.md`, which `node tools/generate_reference.js` writes from the code.

## Development rules

`AGENTS.md` is the entry point of the project constraints; it routes to the rules, skills and workflows under `.agents/`. `node tools/validate_rules.js --strict` checks that tree and runs as part of `node tools/validate.js`. In particular:

- everything lives in this repository: a new game is a new `games/<id>/`, never a new repository, and a foundation change is made once in `tiamat/`;
- keep the projects on stable Godot 4.x and treat `.godot-version` as an updateable CI baseline rather than a permanent patch-version lock;
- prefer built-in Godot features and established, maintained addons, kept under `addons/`;
- preserve stable content, location and spawn ids; a save format change raises `SAVE_VERSION` instead of adding compatibility code;
- add focused GUT coverage for reusable gameplay systems.
