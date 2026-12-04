# Support and diagnostics

Tiamat keeps release diagnostics intentionally small and local.

## Runtime logs

Desktop builds use Godot file logging with:

- log path: `user://logs/<id>.log`, for example `user://logs/farm1.log`
- retained logs: 5
- GDScript call stacks enabled in release builds

Typical host locations:

- Windows: `%APPDATA%\Godot\app_userdata\<Game Name>\logs\`
- Linux: `$XDG_DATA_HOME/godot/app_userdata/<Game Name>/logs/`, usually `~/.local/share/godot/app_userdata/<Game Name>/logs/`

The Web build uses the browser console instead of file logging; Android and iOS log to a file like a computer.

## Diagnostic context

`GameDiagnostics` writes `TIAMAT_DIAGNOSTIC` JSON lines at startup and when a save (an autosave included), a load or a travel fails.

The diagnostic payload contains only technical game context:

- diagnostic schema version
- game application version, and the build: the commit an export was made from (seven characters, `-dirty` when the files had changes), which the title screen also shows beside the version; empty when the game runs from its project
- Godot engine version
- operating system name and version (such as the Android version)
- the view the game lays its screens out in (`view`, such as `480x270`), which a game may make smaller on a phone and in a browser on one so its text reads larger, and whether the device is played by touch from the start (`touch`: a phone, a tablet or a browser on one)
- active locale
- save schema and active save slot
- in-game day/time
- stable Location ID when available

It intentionally does not record user account data, personal files, precise device identifiers, or absolute filesystem paths.

## Player-created support bundle

Desktop builds expose **Settings → Accessibility → Export Support Bundle**. The game writes a ZIP under `user://support/` and the adjacent **Open Support Folder** button opens that directory. A phone or a browser keeps no file the player can reach, so it shows no bundle buttons.

Wherever there is a clipboard (a computer, a phone, a browser), **Copy Support Report** puts a report on the clipboard instead, for the player to paste into a message: the same summary as the bundle's, as one line of JSON, then the end of the newest log (its last 16 KiB, from a full line on), its paths replaced like a bundle's. A phone writes its log like a computer (`debug/file_logging/enable_file_logging.mobile`, which `node tools/link.js` sets) so that its report holds it; a browser writes none, so its report holds only the summary.

The bundle is opt-in and contains:

- a whitelisted runtime/settings summary;
- a summary of each save slot the game has (`GameDefinition.save_slots`), without raw save payloads;
- up to five recent game logs, capped at 2 MiB each;
- a README describing the bundle contents.

Before logs are packaged, known user-data, project, executable and home-directory absolute paths are replaced with placeholders. The bundle never includes raw slot files (`user://saves/slot_<n>.json/.tmp/.bak` and the autosave's `slot_<n>_auto.json/.tmp/.bak`), `settings.json`, local purchased source art, account credentials, or device identifiers; nor does a copied report. Web builds use browser-console diagnostics besides the report and do not expose filesystem support bundles.

## When investigating a report

Ask for:

1. the player-created support bundle when available, a copied support report from a phone or a browser, or the newest `<id>.log` otherwise;
2. the adjacent release `BUILD_INFO.json` when available;
3. the affected raw save slot files only when the problem is specifically save-related and the player chooses to share them;
4. the exact action that triggered the issue.

`BUILD_INFO.json` identifies the game and its version, exact Git commit, actual Godot engine used for the export, whether the source tree was dirty, and the target platform.

Search the log for `TIAMAT_DIAGNOSTIC`, `ERROR:`, and `SCRIPT ERROR:` first.

## Save provenance and safety

Save snapshots record both `game_version` and `engine_version` at the top level, and slot summaries expose them.

The numeric save `version` field is the save-format version and is independent from the game version in `config/version` of `games/<id>/project.godot`. Only a save of the current format loads; there are no migrations. A slot whose files this build cannot read is shown as such on the title screen, and a new game asks before replacing it.

Each slot keeps the player's own save (`slot_<n>.json`) and its autosave (`slot_<n>_auto.json`) apart, so an autosave never replaces a save the player made; the title screen continues from the newer of the two and marks an autosave, and the pause menu loads the player's own save (the autosave while there is none). Loading one deletes the other when it is newer, so the slot goes on from the save the player chose. Both are written the same way: the new save is written to a temporary file, the previous save is renamed to the backup, and the temporary file then replaces the save. A write interrupted at any point leaves an intact file of the three, and loading takes the newest one. A game sets how many slots it has (`GameDefinition.save_slots`, three by default).

Nothing saves while a save loads, a new game starts, or the player travels.

Autosave is enabled by default and:

- attempts a periodic save every 5 real minutes;
- attempts a save after successful world travel;
- attempts a save when the window closes;
- skips unsafe states such as active travel, fishing, or unregistered scenes;
- shows "Autosaved" for a moment on the HUD (`SaveIndicator`) when it saved, instead of a toast;
- tells the player why with a toast when the save could not be written. The log has a `WARNING:` line naming the file and an `autosave_failed` diagnostic.

Players can disable autosave in Settings.
