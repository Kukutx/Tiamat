---
name: game-qa
description: Operate the running game to find, reproduce, fix and regression-test defects in behaviour, UI, text, audio routing, input, saving or performance. Use when the task is to play through or inspect the game and repair what is wrong; not for matching a reference (use replication) or for a code-only review.
---

# Game QA and continuous repair

This skill covers work on the game itself: functional bugs, crashes, wrong state, UI layout and fonts, untranslated or clipped text, animation, input and focus, save and load, long-run stability, and breakage after an engine, addon or dependency upgrade. When a reference exists and the goal is that the two agree, `replication` owns the flow.

The detailed capture procedure — which states to visit, when to take a screenshot, what to keep — is `.agents/prompts/recipes/game-qa.md`; read it when the task includes process screenshots or a full pass over a screen or flow.

## Read first

1. The scope the user named and where output may be written (`artifacts/`).
2. How the game is run: the editor or `godot --path games/<id>` for the windowed game (after `node tools/link.js`), `node tools/smoke_export.js --game <id>` for an exported build, `npm run --prefix tools/web_smoke smoke:web -- --game <id>` for the Web export in Chromium. The log is `user://logs/<id>.log`.
3. The code, tests and data of the area under test, and `.agents/rules/testing.md`.

## The loop

```text
operate the game
-> check task progress
-> check for anomalies
-> candidate problem
-> reset
-> replay
-> classify: game defect / agent or driver mistake / environment issue / expected behaviour / unknown
-> shortest reproduction
-> fix the cause
-> run again
-> replay the reproduction
-> necessary regression
-> continue exploring
```

## Two checks after every important action

- **Task progress**: did the action achieve what it was meant to?
- **Anomaly**: did anything unrelated go wrong — a visual jump, clipped or overflowing text, a label that kept the old language, a wrong state, an audio cue on the wrong bus, a slow frame, an `ERROR:` or `WARNING:` line in the log?

An anomaly is a candidate. It becomes a defect only after it has been replayed from a reset state, or when a crash, trace or state dump already points at the game's code; in that case keep the note that it could not be replayed.

## What to cover in this game

- Both locales (English and Simplified Chinese), switching the locale while a screen is open.
- Keyboard and gamepad: every menu opens with a valid focus target and focus never escapes to the screen behind it.
- The save lifecycle: save, load, quick save and quick load, every slot the game has (`GameDefinition.save_slots`), a slot whose autosave is newer than the player's save and one whose save is newer (Continue takes the newer; the pause menu loads the player's own), a save made before the change under test.
- Time passing: day change, festival days, staying up past the late-night minute, defeat.
- Travel between locations and the state that must survive it.
- The windowed game for anything guarded by a headless check, because the automated suite never runs that code (`.agents/rules/testing.md`).

## Random play at scale

A game's random-play soak (`test/runtime/random_play_soak.gd`) plays another run for another seed, `TIAMAT_PLAY_SEED=<n>`, and plays longer for `TIAMAT_PLAY_FRAMES=<frames>` (60 a second, in real time, counted from the start of play). Each seed plays under settings of its own, which the run prints: switches turned, a text speed, the touch controls' size, the game's options, its fades half the time, a clock that passes the day in a minute half the time (`play_settings.gd`), and the maker of the gamepad its pad part plays with; before the pad part, a share of its steps play the mouse (`mouse_hand.gd`). A sweep runs it under many seeds after one import of the game: `node tools/validate.js --seeds 101-120 [--frames <n>] --game <id>` (`--scaffold <name>` sweeps a new game from a starter). On Linux, runs side by side (`--jobs <n>`) each take their own `XDG_DATA_HOME`, which holds `user://` there, so no two share a save; elsewhere, runs go one after another. A failed run's log goes to `artifacts/<id>/soak/seed-<n>.log`, and the sweep ends with the command that plays it again. `.github/workflows/soak-sweep.yml` sweeps every game and every new game each week under seeds no earlier sweep played. A run that fails tells what held the game and the latest presses, and plays the same again with its seed and its length, up to its first travel: the length moves the gamepad and touch parts and the times the game is sent away. Menus that overflow only with long names, and a menu that held the player still as a scene change took it, each showed up first in a sweep.

## Make it stay fixed

A reproduction that is stable becomes a GUT test under `games/<id>/test/unit/` or a check in `games/farm1/test/runtime/world_services_smoke.gd`. Do not leave a fixed defect guarded only by repeating the steps by hand.

## Boundaries

- A mistake in the steps taken is not a game defect.
- Testing does not authorize publishing, tagging or any write outside the repository.

## Minimum verification

- The original failing path can be reproduced.
- The cause was changed, not only the symptom.
- The same path passes when replayed.
- The directly related regression passes: `node tools/validate.js --skip-soak` for an ordinary fix, with the soak when save, load or day progression was touched.
