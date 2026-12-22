# Localization

Tiamat separates interface localization from authored dialogue localization.

## Supported UI locales

Source text is English (`en`). A game supports English and every locale it registers a translation catalog for in `locale/translations`; `GameLocales.supported()` reads them from `TranslationServer`, and the language picker names each one in its own language. Farm1 and a new game support:

- `en` — English
- `zh_CN` — Simplified Chinese

The selected locale is stored in `user://settings.json` by `GameSettings` and applied through Godot's `TranslationServer`. The first launch, before there is a settings file, speaks the supported locale nearest the system's language (`GameLocales.nearest()`: the same locale, else one of the same language, so a Traditional Chinese system reads Simplified Chinese, else English); a test run sets `GameLocales.system` to English. Runtime-created HUD/menu/interact text must pass through `tr(...)`; input prompts also update when the active input device changes, and name a key as the player's keyboard layout prints it (`ControlBindings.key_text()`: on AZERTY the key where QWERTY has A is named Q), where the display server can read the layout (Windows, macOS, X11, Wayland).

The settings menu exposes the locale selector and persists changes automatically.

## UI strings

Text is translated in the layer that owns it, so a string the foundation shows is translated once for every game:

```text
tiamat/core/i18n/core.<locale>.po                 the core's text
tiamat/modules/<module>/i18n/<module>.<locale>.po each module's text
games/<id>/game/i18n/ui.<locale>.po                 the game's own text, data and dialogue
```

A game registers, in `locale/translations` of its `project.godot`, the catalogs of the core, of every module it uses and its own; `node tools/link.js` writes that list from the catalogs under `tiamat/core/i18n/`, each listed module's `i18n/` and the game's `game/i18n/`. A module with no text of its own (`damage`) has no catalog. Farm1 registers the core, its eight module catalogs and `games/farm1/game/i18n/ui.zh_CN.po`; Ember Depths the core, `combat`, `dialogue`, `items`, `roguelite` and `skills` and its own; Iron Banners the core, `cards`, `dialogue`, `rts` and `tactics` and its own; a game created by `node tools/new_game.js` starts with the core's catalog and its own.

Scene-authored Control text participates in Godot translation automatically. Runtime-created text must use `tr(...)` or `TranslationServer.translate(...)` for translatable labels.

Stable gameplay IDs, save keys, resource IDs, location IDs and internal enum/string values must never be translated.

`tools/check_localization.js` scans runtime translation calls, player-visible scene properties, authored Dialogue Manager lines/responses, and player-facing data resource fields such as `display_name`, `short_name`, `title`, `description`, `subject`, `body`, `role`, `activity` and a calendar's `season_names`. For each locale the game registers, every string of a layer needs a non-empty entry in a catalog of that layer or of a layer below it (the core below a module, the modules a module requires, directly or not, below it, everything below the game). It also fails when the game does not register a catalog that a layer it uses ships for that locale, and when two registered catalogs translate the same string, so each string has one owner. A Chinese or Japanese translation writes its own punctuation: it fails on `...` (write `……`) and on a Latin `,;:!?()` beside one of its words (write `，；：！？（）`).

The check also keeps every entry in the right catalog. An entry has to translate a string its own layer holds anywhere: a script literal, a scene or resource property, or a dialogue line. An entry no text of its layer holds is reported, so a removed string takes its entry with it. A string that a layer below also holds is translated by the lowest such layer: the core's text in the core's catalog, a module's in that module's catalog rather than in the catalog of a module that requires it, and never in a game's. Two modules of which neither requires the other each translate a string both hold (lifesim and progression both say "Claimed"), and the check makes them translate it alike. This covers the text the coverage scan below cannot see, such as the control labels and the skill names, so every game that uses those layers gets their translation. This check is part of `tools/validate.js` and therefore part of CI and release readiness.

## What the coverage gate can and cannot see

`tools/check_localization.js` reads a game's own `games/<id>/game/`, `tiamat/core/` and the modules the game uses (`tiamat/modules/<module>/`), and finds a string only in these positions:

- in `.gd` scripts: every string literal that sits directly in the first argument of `tr("...")`, `GameEvents.toast("...")`, `GameEvents.toastf("...")` or `set_prompt("...")`, including both branches of a conditional, and the singular and plural literals of `tr_n("...", "...", count)`;
- in `.gd` scripts: the default of an exported text property (`@export var display_name := "..."`) or text list (`@export var season_names := PackedStringArray([...])`) and a literal assigned to a text property from code (`interactable.prompt_text = "..."`);
- in `.gd` scripts, `.tscn` scenes and `.tres` resources: the texts of a text dictionary (`hints`, what a `ControlsLine` says each control does), as the default of its export (`@export var hints: Dictionary[StringName, String] = {&"jump": "Jump"}`) or as its value in a scene or resource;
- in `.tscn` scenes: the properties `text`, `display_name`, `station_name`, `idle_text`, `dialog_text`, `prompt_text`, `title`, `ok_button_text`, `cancel_button_text`, `placeholder_text`, `tooltip_text`, `accessibility_name`, `accessibility_description`, `pending_text` and `completed_text`;
- in `.tres` resources, such as a game's data and the controls and calendar of its `game_definition.tres`: `display_name`, `short_name`, `title`, `description`, `subject`, `body`, `role`, `activity` and a control's `group`, and each name in `season_names`;
- authored lines and responses in the game's `.dialogue` files.

A player-visible string anywhere else passes the gate without a translation. The usual ways to end up there:

- the string is kept in a constant, a dictionary or a variable and translated later, such as `tr(message)` on a message that arrived through a signal or `tr(SKILL_NAMES[skill])`;
- a service returns finished English text and the caller translates the result;
- the string is passed through a helper before it reaches a translation call, such as a private `_commit(message)` that ends in `GameEvents.toast(message)`.

Write each visible string as its own literal call so the gate covers it. Where a string has to travel as data, add its PO entry by hand in the catalog of the layer whose code or data holds it, and say so in the change. Nothing reports such an entry missing; the placement check above only makes sure that it sits in the right catalog and is removed with its string.

The gate proves that an entry exists, not that the text is shown translated. `games/farm1/test/unit/test_localized_runtime_text.gd` covers that half: it switches to Simplified Chinese, asks the services for the text they format for the HUD and the menus, and fails on an untranslated word.

## Translate the template, then format

`tr()` looks up the exact source text. Text that was formatted first can never match an entry: `"Slot %d" % slot` followed by `tr()` looks up `Slot 2`.

- Format after translating: `tr("Save Slot %d") % slot`.
- A service that produces text for the UI translates its own template (`tr("Game saved · Slot %d") % slot`), or hands over the template and its arguments, instead of returning a finished English sentence. `GameEvents.toastf(template, args)` and `Interactable.set_prompt(template, args)` translate the template and every `String` argument, then format. The summaries, save and load results and status lines that services return are already in the current language; a caller shows them as they are.
- Text typed by the player is data and is not passed to `tr()`; that includes handing it to `toastf` as an argument.
- Build a sentence from one template with placeholders rather than joining translated fragments, so the word order can differ between languages.
- Join a list the player reads (names, changes, what something needs) with `GameText.list(parts)`, not `", ".join(parts)`: the core's catalog translates its separator, so Chinese reads `凝胶、矿石`. Join a list of whole phrases (the ways to get an item) with `GameText.clauses(parts)`, not `"; ".join(parts)`, which Chinese reads as `铁匠铺有售；宝箱中找到`. Follow a text with a note in brackets through `GameText.aside(note)`, not `" (%s)" % note`: Chinese reads `炖菜（+20 体力）`. `tools/check_code.js` rejects a separator or brackets of their own outside a warning.
- A wait that gives the player time to read a text grows with `GameText.reading_seconds(text)`, not `text.length()`: a Chinese character carries about as much as four Latin letters (`CJK_READING_WEIGHT`), so a line counted by its characters goes by four times too fast in Chinese. A dialogue's auto-advance and a `StatusLine`'s messages wait so; a dialogue's line, which a RichTextLabel draws, is measured without its BBCode tags (`bbcode`), a plain label's text with its brackets.
- A sentence that names a control names it by its action in braces (`Press {interact} to continue`, `{move}` for the movement, `{ui_cancel}` for the engine's cancel) and reads through `InputPrompts.name_controls()`, which names each as the device in use performs it; a hint and a `ControlsLabel` do so themselves. Its translation keeps every name in braces, in any order (`tools/check_localization.js` holds it to them). A Chinese sentence keeps spaces around the name (`用 {move} 移动`, `按 {interact} 继续`), since a key's name is a Latin word (`用 WASD 移动`). A stick's or a touch button's name is a Chinese word: `name_controls()` sets it in the marks the core's catalog gives `CONTROL_NAME` (【】, `GameText.control()`), so it never runs into a verb that reads the same, and joins it to the words beside it (`用【摇杆】移动`, `按【跳跃】跳跃`, not `按跳跃跳跃`). A prompt that names a control on its own, before or after what it does, sets any name in those marks (`GameText.control(name, true)`: `[E] Open` and `【E】打开` at an interaction, `坚守【Y】` on an rts command), and a list of controls a word of the language alone (`【左摇杆 / 十字键】移动 · A 使用` on the HUD's `ControlsLine`). The d-pad and the sticks are named in the player's language (`十字键 ↑`, `左摇杆`), a pad's printed letters and symbols as they are.

## Room for longer text

A translation often runs a third longer than the English (German, French), and a phone held sideways shows a view only 270 pixels high, so every menu leaves its text room to grow. A menu's title wraps (`autowrap_mode`), and so do the buttons of a list (`MenuLayer.list_button()`), so a long name or a long translation takes a second line instead of widening the menu past the view; lines that may outgrow a phone's view sit in a `ScrollContainer`, and a `MenuHeight` lets the panel show more of them in a taller view. Every menu's fit test (`MenuFit.find_overflow_in_views()`) lays the menu out in each view the game names, then again in English a third longer, in brackets, through Godot's pseudolocalization (`MenuFit.show_text()`), and fails on what reaches outside the view; every screen (a HUD, the title screen) is held to its view in it too, whether or not the game's view widens on a wider screen (`test_screens_fit.gd`), and the random-play soak plays its keys in it. A line of controls across the foot of a HUD (`ControlsLine`) leaves out the controls past its width, the last first; the title screen's column widens with the view and a long name shrinks to it, as its translation draws (`ReadableText.fit_width()` measures the text a label shows).

## Counts

Text with a count that changes the words uses `tr_n(singular, plural, count)` and is formatted after it: `tr_n("%d heart", "%d hearts", hearts) % hearts`. Its catalog entry names both and has every plural form the language has, as the catalog's `Plural-Forms` header counts them (one form for Chinese):

```text
msgid "%d heart"
msgid_plural "%d hearts"
msgstr[0] "%d 颗心"
```

Every catalog's header carries `Plural-Forms`; Godot reads no plural entry without it. The check reports a count without such an entry, an entry with another plural, and one with a form missing.

## Text set from code and switching the locale

Text assigned from code keeps the language it was assigned in: a label given `tr("Hello")` still shows the English text after the locale changes, while text typed into a scene property is re-translated by the engine. Confirmed on Godot 4.7.2.

Any node that assigns visible text from code connects `GameSettings.locale_changed` and runs its refresh again, as `world_hud.gd`, `farm_plot.gd` and the menus do. A new label, prompt or list filled from code needs the same connection, otherwise it is correct at startup and wrong after the player changes the language in Settings. A text that names a control connects `InputPrompts.prompts_changed` instead, which fires on a change of language too, and on a change of device or binding, as `interaction_controller.gd`, `ControlsLabel` and a hint's `StatusLine` do.

## Dialogue

Dialogue Manager remains the authored-dialogue layer. A game's dialogue source files under `games/<id>/game/dialogue/` are registered as translation sources in its `project.godot`. Their lines and player responses are translated in the game's `game/i18n/ui.zh_CN.po` under the `dialogue` PO context, and so are the character names, which the dialogue module's `DialogueBalloon` translates with that context. A hint's text (`HintData.text`) is translated as written, its controls in braces (`{interact}`) kept as they are in the translation, since they are filled in after it; so is the text of a `ControlsLabel`, a label in a scene that tells how to play (a sign: `Hold {jump} to leap higher.`), which names its controls anew as the player picks up another device. A label in a scene whose text has a control in braces is a `ControlsLabel` (`tools/check_code.js` holds every scene to it), since any other label shows the braces as they are; the platformer starter's welcome sign is one.

Keep dialogue translation data separate from gameplay state. Translation changes must not alter dialogue title IDs used by heart events or NPC progression.

## Adding a locale

1. Add a `<name>.<locale>.po` catalog to the core, to every module the game uses and to the game.
2. Run `node tools/link.js`, which registers them in the game's `locale/translations`; the locale then appears in the language picker. If `GameLocales.NAMES` lacks the language's own name, add it there.
3. Add/extend automated translation tests.
4. Verify the locale through the settings menu and a real exported build.
5. Run the game's GUT tests: `test_theme_font` names every character of the new catalogs that the game's font lacks (its theme's, else the core's). The core's font (`tiamat/core/ui/fonts/noto_sans_sc.woff2`) holds Simplified Chinese; for characters it lacks, run `node tools/subset_font.js --source <the full Noto Sans SC> --replace` after adding the text (`--dry-run` first tells what it would write), or give the game's theme a font of the locale's script. A game that draws its words in fonts of its own cut the same way (MFarm's, `game/fonts/`) cuts them again with `--output`, and `--game <id>` where a font shows only that game's words.
