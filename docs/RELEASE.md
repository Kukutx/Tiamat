# Release process

Every game under `games/` has reproducible Windows, Linux, macOS, Android and Web exports, strict source validation, native package smoke tests, an Android package check and a real-browser Web smoke test. `tools/lib/targets.js` lists the targets, their presets, outputs and packages in one place. A release is one game at one version; the foundation and the addons it ships are the ones in the same commit.

## Prerequisites

- A valid SemVer in `config/version` of the game's `games/<id>/project.godot`.
- A compatible stable Godot 4.x build. Normal release exports must match the shared `.godot-version` baseline; `licenses/GODOT_VERSION.txt` and the official Godot legal bundle must match that same baseline.
- Matching Godot export templates.
- For the Android export, an Android SDK with `platform-tools` and `build-tools` (`ANDROID_HOME`) and a JDK (`JAVA_HOME`); GitHub's Ubuntu runners have both.
- Node.js 26+ (the current LTS) for the repository tooling and the Playwright Web-export smoke test.

Install the export templates for the current shared baseline with:

```text
node tools/install_export_templates.js
```

Every tool below that works on one game takes `--game <id>`, else `TIAMAT_GAME`, else the only registered game (`npm run --prefix tools/web_smoke smoke:web -- --game <id>` for the browser smoke). `node tools/validate.js` takes `--game <id>` as often as needed and validates every registered game without it.

## One-command local release check

The preferred pre-release command is:

```text
node tools/release_readiness.js --game <id>
```

It performs:

1. repository, instruction and licensed-asset safety checks and `git diff --check` on project-owned files;
2. the repository checks of `tools/validate.js`: the agent rules and routing check (`tools/validate_rules.js --strict`), the layer dependency check (`tools/check_layers.js`), the code guardrails (`tools/check_code.js`), the exported-assets check (`tools/check_assets.js`: no export ships an imported file nothing exported names, and none leaves out a file one names), each game's project settings against the manifests, the reference pages (`tools/generate_reference.js --check`), the tool tests (`node --test "tools/*.test.js"`), the engine baseline and its legal bundle, the deterministic packaging self-test, and a game freshly created from `tiamat/templates/new_game/` that must import, boot and run its runtime smoke;
3. the game checks of `tools/validate.js`: its links, its version, Simplified Chinese localization coverage, a clean Godot import from a regenerated `.godot/` cache, GUT unit tests (which also load every script and scene under its `res://game` and `res://tiamat`), every runtime script under its `test/runtime/` (for Farm1 the life-simulation smoke and a three-year long-horizon soak with 336 day transitions, 12 real disk save and load round trips and the Year 4 boundary; for Dungeon1, Strategy1, Platformer1, MFarm and Farm1 a minute of random play, and for a new game, from any starter, a third of one, `random_play_soak.gd`, whose first part is played with keys in the game's English a third longer, as a long translation has it, the next fifth with a gamepad (each action by a button or stick way the input map gives it on a pad, so the prompts name the pad's buttons and the menus step by the d-pad and the stick), and its second half by touch (the stick, the game's on-screen buttons, taps on what is open) in the view a phone held sideways shows and in the game's next language, and which three times sends the game away as a phone or a browser tab does (the focus lost, the app paused: it autosaves where it can and opens the pause menu) and either comes back to it or, as when the system ended it there, starts it again on its title and continues the slot, which fails on any error or warning, whenever what is open (a menu, a talk, a minigame, a dialog window) stays reaching outside the view, whenever what holds the player with controls to use (a menu, a talk's answers), played with keys or a pad, holds no focus of its own or holds it on a disabled button, whenever Back does not bring play back from what is open, whenever the game started again does not continue the slot into a place with a player in it, where the game's own work in a place cost more than 4 ms a frame in play, and where the save of where its run ended, read back with any of a sample of its values made another kind of value or taken out, as a hand edit leaves it, or loaded in full edited all over, prints an error or leaves the player out of the world) and a main-scene boot;
4. Windows, Linux, macOS, Android and Web release exports;
5. resource-pack content verification: the main scene, the game definition, every autoload script, every translation and the runtime files of its addons must be present, while tests, GUT, `game.json`, `.gutconfig.json`, local licensed raw art, addon editor files and repository-only files must be absent;
6. distribution license and notices copied beside each platform payload;
7. the native exported-build smoke on the host platform, which fails on any error or warning line, the Android package check (its manifest, code, arm64 engine library and game assets, and `apksigner verify` when the SDK has it) and the Web payload validation;
8. deterministic npm install and Chromium setup, then a Playwright browser launch of the Web export with console, page and network error checks plus live resize checks at 1280×720, 1024×768, 2560×1080 and 800×600; the Godot canvas must remain visible and fully contained in each viewport; then the same export in the browser of an Android phone (Pixel 7), tapped once and held sideways and then upright, where the canvas must fill the screen at the phone's own pixels; on each, the game's startup diagnostic must name the view it lays its screens out in there (on the phone the one the game names for phones, `viewport_width.mobile`) and whether it starts on touch (on the phone only); on the computer, the page filled the screen and left it outside the game's settings (a browser's Escape), in a browser that reports such a page as `display-mode: fullscreen` as a desktop one does, the game's Fullscreen setting must follow it both ways (`FullscreenWatch`), and the page filling the screen, in a browser that turns it as an Android phone's does, must turn it the way the game is held, wider or taller (`WebScreenTurn`; a game held any way up turns none); then the game, started from its title with Enter (a game that plays at once needs none), must keep the screen from sleeping through the browser's wake lock (`WebScreenWake`), which its title must not, and, its page then hidden with no frame run (as a phone hides a page it may close unseen), must write its files to the browser's storage, a save it made as the page hid among them (`WebSaveFlush`); and, for a game that installs as an app, its manifest must name it, open it filling the screen and give its three icons, its service worker must keep the page, the engine and the pack by the second visit, and a third visit with the network cut must start the game; opened as an app, as the home screen opens it, the game must ask the browser to keep its saves, which in a tab it must not; then, with a newer version out (the server's worker changes, as a new export's does), the title of the next visit, opened by the site's own address, must ask to update, and Update, with the network cut, must open the game again in it on the manifest's start page while another page of the game, which must have started, plays on, the worker keeping the newer version alone;
9. deterministic archive packaging through `tools/package_release.js`, with sorted paths, commit-derived timestamps and canonical permissions and ownership metadata;
10. package identity verification and the release manifest through `tools/generate_release_manifest.js`.

Use `--skip-browser-smoke` only when browser tooling is intentionally unavailable. A release candidate should pass without that switch. `tools/release_readiness.js` also requires a clean Git working tree so packaged `BUILD_INFO.json` can point to one exact commit with `dirty=false`. `tools/validate.js` runs steps 2 and 3 and is the single local validation entry point; `--skip-soak` exists only for fast local iteration, and CI and release candidates run the soak. A Godot step fails on a non-zero exit code or on any `ERROR:` or `SCRIPT ERROR:` output line, except the failure of GUT's online version check (a request to api.github.com that a shared CI address often finds over its rate limit), which is reported instead.

Expected outputs, named after `config/name` in the game's `project.godot` with anything but letters, digits, `_` and `-` removed (`<Name>` below; `Farm1` for Farm1):

- `build/<id>/windows/<Name>.exe`
- `build/<id>/linux/<Name>.x86_64`
- `build/<id>/macos/<Name>.app` (a universal bundle, ad-hoc signed)
- `build/<id>/android/<Name>.apk` (arm64-v8a and x86_64)
- `build/<id>/web/index.html`, which installs as an app (a progressive web app: `progressive_web_app/enabled=true` in the game's Web preset, on in every game made from the template): a phone adds it to its home screen and opens it filling the screen (`progressive_web_app/display=0`), held as the game is held (`window/handheld/orientation`) on its boot colour, both of which `node tools/link.js` writes into the preset; its service worker keeps the whole game from the first visit on (the engine and the pack too, which Godot's worker leaves to a later visit), so later starts load nothing again and start with no network. `tools/export.js` adds the boot picture and the manifest to what the worker keeps, which Godot's worker leaves out. The worker keeps the version the player opened until every page of the game closes, which a phone may not do for weeks: when a newer version waits, which it does only once the worker keeps all of it, the title asks whether to open the game again in it (`WebAppUpdate`, `ConfirmUpdate`), where nothing played is lost, on the page an installed app opens (the manifest's start URL) whichever address the player came by; it takes over with no network too, a version that takes over only after the title gave the menu back leaves the game playing, and another page of the game, mid-play, plays on in its version. `tools/export.js` fails when an engine's worker no longer takes the message that lets a newer version take over the pages without opening them again. Opened from the home screen, the game asks the browser to keep its saves (`WebSaveKeeping`), which a browser short of space would otherwise delete with the rest of the site's data; in a tab it asks nothing, since some browsers would put the question to the player in a prompt.

Generated build, browser and diagnostic artifacts are ignored by Git. Dialogue Manager release packs retain the runtime, compiler, settings, balloon and l10n resources required by `DialogueManager`, while its editor-only assets, components, views and plugin, import, export and inspector code are excluded and verified absent from the PCK. Every platform output also contains `BUILD_INFO.json`, `THIRD_PARTY_NOTICES.md` and the `licenses/` directory. `BUILD_INFO.json` records the game id, its version, the actual Godot version, the Git commit, the dirty state and the target platform. These distribution files are written after PCK verification and are not part of `res://`.

## Continuous integration

`.github/workflows/ci.yml` runs on pull requests and pushes to `main`/`master`.

The workflow:

1. picks the games the run covers (`node tools/ci.js games`): every game, except on a pull request that changes nothing but some games' own `games/<id>/` directories, which covers only those games, and on one that changes only documentation (`*.md` files and `docs/`), which covers none and runs the repository checks alone;
2. runs the repository checks once (`node tools/validate.js --no-games --no-scaffolds`) and, beside them, creates each game a new game begins as (on the core alone, with every module and from each starter, which `node tools/ci.js scaffolds` lists) and validates it in a job of its own (`node tools/validate.js --scaffold <name>`), except on a pull request that changes nothing but documentation and games' own directories, which no new game reads; the builds below do not wait for these jobs, which check no registered game;
3. validates each covered game from a clean import (`node tools/validate.js --no-repository --game <id> --clean-import`);
4. exports each covered game for Windows, Linux, macOS, Android and Web, and checks the Android package;
5. checks the Web payload, launches it in Chromium and uploads the browser diagnostics;
6. launches the exported Windows build on a Windows runner, the Linux build on a Linux runner and the macOS build on a macOS runner;
7. treats Godot `ERROR:` and `SCRIPT ERROR:` log lines as failures even when the engine process returns exit code 0;
8. ends with `CI result` (`node tools/ci.js result`), which fails when any job above failed or was cancelled and passes when the jobs a documentation change skips had nothing to do.

Every job has a time limit (`timeout-minutes`), so a hung engine or browser fails its job instead of holding the run. `CI result` is the one check for branch protection to require; a change should not be merged while it fails.

## Publishing a release

First bump and commit the game's version, then tag that exact version:

```text
node tools/update_game_version.js --game farm1 --version 0.2.0
git add games/farm1/project.godot games/farm1/export_presets.cfg
git commit -m "chore(farm1): release 0.2.0"
git tag game/farm1/v0.2.0
git push origin game/farm1/v0.2.0
```

The Release workflow rejects a tag unless it is exactly `game/<id>/v` plus the version committed in that game's `project.godot`.

`.github/workflows/release.yml` validates the source (the repository checks and that game), exports every target, packages them with the repository-owned deterministic packager, performs Web browser smoke, Windows, Linux and macOS packaged-build smoke and the Android package check, validates package-internal identity, and only then publishes the GitHub Release `<config/name> <version>` (the game's `application/config/name`) for that tag. Its notes list the commits since that game's previous release tag, those that change the game first and then those that change the foundation it is built on (the core, its modules, its addons and the tools). A version with a pre-release suffix (`0.2.0-beta.1`) is published as a pre-release and never as the latest release. The packager derives archive timestamps from `SOURCE_DATE_EPOCH` when set or from the Git commit timestamp, sorts every member path and normalizes modes and ownership, so repackaging the same payload is byte-for-byte stable.

Published assets, from `dist/<id>/`:

- `<Name>-windows-x86_64.zip`
- `<Name>-linux-x86_64.tar.gz`
- `<Name>-macos-universal.zip`
- `<Name>-android.zip` (the `.apk` with its notices)
- `<Name>-web.zip`
- `RELEASE_MANIFEST.json`
- `SHA256SUMS.txt`

Before publishing, `tools/generate_release_manifest.js` opens every ZIP and TAR package and verifies its internal `BUILD_INFO.json`, the game id and version, the Godot version, the exact Git commit, the clean-source flag, the target name, the Godot legal marker, third-party notices and required license files. Only then does it emit the external manifest and checksums. `RELEASE_MANIFEST.json` records the game id and version, the Godot and legal-bundle version, the versions of the addons the game links and the SHA-256 and size of every platform package.

The workflow can also be started manually, with a `game` input, to test packaging and smoke checks without publishing a GitHub Release. A manual `engine_version` override is treated as a compatibility build: exports explicitly use `--allow-engine-drift`, synchronize a temporary Godot legal bundle to that actual stable engine, and are not publishable release candidates. Tag-triggered releases use the committed `.godot-version` baseline.

## The app icon

A game's icon is its `application/config/icon`: the window's, the macOS bundle's and the one Android draws from. A phone's launcher draws an app's icon as two layers and shows only their middle two thirds, cut to its own shape (a circle, a rounded square), as does the splash screen of Android 12 and later; given the icon whole, it would cut off its edges. So `node tools/render_android_icon.js --game <id>` draws the icon into the middle of a foreground layer, a pixel-art icon kept crisp, over a background of the colour of the icon's edge, into `games/<id>/android_icon/` (which no pack carries), and `node tools/link.js` names the two layers in the game's Android preset. Run it again after changing the icon: `tools/repository.test.js` fails until it has, since the layers record the icon they were drawn from. A new game starts with the template's.

The game opens on that icon too, not the engine's logo. The layers' record keeps the background's colour, and `node tools/link.js` sets the game's boot splash to the foreground layer at its own size on that colour (`application/boot_splash/*`), which a browser's loading page shows as well. On Android the system splash, the same icon on the same colour, stays until the game runs (`splash_screen/disable_godot_boot_splash` in the Android preset), so the launch goes from the icon straight to the game. The foreground is exported for the splash although `android_icon/` is not imported: the engine packs the boot splash image as a file of its own.

## Secrets and signing

Signing and notarization credentials are never committed to the repository or printed in a log.

- Windows and Linux packages are unsigned.
- The macOS bundle is ad-hoc signed by the engine, so it runs on Apple silicon; it is not notarized, so Gatekeeper asks once before the first launch. Notarization needs an Apple Developer account and its credentials as secrets.
- The Android package is always signed. A release signs it with the game's release key when the repository secrets `ANDROID_KEYSTORE_BASE64` (the keystore, base64-encoded), `ANDROID_KEYSTORE_USER` (its alias) and `ANDROID_KEYSTORE_PASSWORD` are set; `tools/export.js` writes the keystore to a temporary file that only the export reads. Without them it signs with a throwaway key made for that export, which installs and runs but cannot update an install signed by another key, so a store release needs the secrets. `BUILD_INFO.json` records which (`release-keystore` or `throwaway-key`). The keystore fields of every game's Android preset are kept empty by `node tools/link.js`.

## Licensed assets

Raw purchased assets under a game's `game/art/licensed/` are excluded from Git and must not be redistributed. Release scenes must remain runnable with committed runtime-safe assets or fallbacks. See `docs/LICENSED_ASSETS.md`.
