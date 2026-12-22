const fs = require("node:fs");
const path = require("node:path");
const { fail, main, parseToolArgs, rootPath } = require("./lib/common");
const { gamePath, projectSetting, projectString, readFoundation, resolveGames } = require("./lib/games");
const { placeholders } = require("./lib/format_text");

// Player-visible text is translated in the layer that owns it: the core and
// each module ship their own catalogs under <layer>/i18n/<name>.<locale>.po,
// and a game translates only its own text. A game registers the catalogs of
// every layer it uses in locale/translations, and a layer's text may be
// translated only by its own catalogs or those of the layers below it (the
// core, and the modules a module requires, directly or not). An entry
// translates text its own layer holds, and text that a layer below holds is
// translated by the lowest such layer, so every game that uses that layer gets
// the translation.
function textLayers(game) {
  const foundation = readFoundation();
  const core = { name: "tiamat/core", root: rootPath("tiamat", "core"), res: "res://tiamat/core/", below: [] };
  const required = (module, seen = new Set()) => {
    for (const name of foundation.modules[module]?.requires || []) {
      if (!seen.has(name)) {
        seen.add(name);
        required(name, seen);
      }
    }
    return seen;
  };
  const modules = game.modules.map((module) => ({
    name: `tiamat/modules/${module}`,
    root: rootPath("tiamat", "modules", module),
    res: `res://tiamat/modules/${module}/`,
    below: [core.name, ...[...required(module)].sort().map((name) => `tiamat/modules/${name}`)],
  }));
  // The title screen shows the game's name and description from its
  // project.godot: the description is text to translate, and the game's
  // catalog may translate its name too (MFarm is 麦田物语 in Chinese).
  const description = projectString(game, "application", "config/description");
  const gameName = projectString(game, "application", "config/name");
  const own = {
    name: `games/${game.id}`,
    root: gamePath(game, "game"),
    res: "res://game/",
    below: [core.name, ...modules.map((layer) => layer.name)],
    game: true,
    projectText: description ? [description] : [],
    projectNames: gameName ? [gameName] : [],
  };
  return [core, ...modules, own];
}

const CATALOG_RE = /^[\w-]+\.([A-Za-z]{2,3}(?:_[A-Za-z0-9]+)?)\.po$/;

// The catalogs a foundation layer ships, by locale.
function shippedCatalogs(layer) {
  const directory = path.join(layer.root, "i18n");
  const catalogs = new Map();
  if (!fs.existsSync(directory)) return catalogs;
  for (const name of fs.readdirSync(directory).sort()) {
    const match = CATALOG_RE.exec(name);
    if (match) catalogs.set(match[1], `${layer.res}i18n/${name}`);
  }
  return catalogs;
}

// The translation catalogs the game registers in project.godot.
function registeredCatalogs(game, layers) {
  const raw = projectSetting(game, "internationalization", "locale/translations") || "";
  const catalogs = [];
  for (const [, res] of raw.matchAll(/"(res:\/\/[^"]+\.po)"/g)) {
    const layer = layers.find((candidate) => res.startsWith(candidate.res));
    const match = CATALOG_RE.exec(path.posix.basename(res));
    if (!layer) fail(`games/${game.id}/project.godot registers ${res}, which belongs to no layer the game uses.`);
    if (!match) fail(`games/${game.id}/project.godot registers ${res}; a catalog is named <name>.<locale>.po.`);
    const file = path.join(layer.root, ...res.slice(layer.res.length).split("/"));
    if (!fs.existsSync(file)) fail(`games/${game.id}/project.godot registers ${res}, which does not exist.`);
    catalogs.push({ res, file, layer: layer.name, locale: match[1] });
  }
  if (catalogs.length === 0) fail(`games/${game.id}/project.godot registers no .po translation in locale/translations.`);
  return catalogs;
}

// Calls whose first argument is player-visible source text, including a toast
// sent through a reference to GameEvents (`events.call("toastf", "...", args)`)
// and text a static function translates (`TranslationServer.translate()`).
const CALL_RE = /(?:\btr|\bTranslationServer\.translate|GameEvents\.toastf?|\bset_prompt)\(|\.call\("toastf?",\s*/g;

// The name a stat is registered with (`GameStats.register_stat(&"attack_damage",
// "Attack")`), which the player reads in what content changes.
const STAT_NAME_RE = /\bregister_stat\(\s*[^,()"]+,\s*"((?:[^"\\]|\\.)*)"/g;

// The title of a page a module adds to the pause menu (`PauseMenu.add_page(&"items",
// "Items", ...)`), which its button shows.
const PAGE_TITLE_RE = /\badd_page\(\s*[^,()"]+,\s*"((?:[^"\\]|\\.)*)"/g;

// A count's text, its singular and plural (`tr_n("%d heart", "%d hearts", n)`),
// which a catalog translates as one entry with every plural form its language
// has.
const PLURAL_CALL_RE = /\btr_n\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"/g;

// Player-facing fields of data resources.
const DATA_RE = /^(?:display_name|short_name|title|description|subject|body|text|role|activity|group|score_name) = "((?:[^"\\]|\\.)*)"$/gm;

// Player-facing lists of text in data resources, such as a calendar's seasons
// or what an NPC answers a chat topic or the choices of a player option
// (`GameOption.choices`), and the exported defaults of those lists.
const TEXT_LISTS = ["season_names", "rule_replies", "choices"];
const DATA_LIST_RE = new RegExp(`^(?:${TEXT_LISTS.join("|")}) = PackedStringArray\\((.*)\\)$`, "gm");
const EXPORT_LIST_DEFAULT_RE = new RegExp(`^@export var (?:${TEXT_LISTS.join("|")})\\b[^=\\n]*=\\s*PackedStringArray\\(\\[(.*)\\]\\)`, "gm");
const STRING_RE = /"((?:[^"\\]|\\.)*)"/g;

// Player-facing dictionaries of text, id -> text, such as what each control on
// the HUD does (`ControlsLine.hints`): in scenes and resources, and the
// exported defaults of the scripts that declare them.
const TEXT_DICTIONARIES = ["hints"];
const DATA_DICTIONARY_RE = new RegExp(`^(?:${TEXT_DICTIONARIES.join("|")}) = Dictionary\\[StringName, String\\]\\(\\{([\\s\\S]*?)\\}\\)$`, "gm");
const EXPORT_DICTIONARY_DEFAULT_RE = new RegExp(`^@export var (?:${TEXT_DICTIONARIES.join("|")})\\b[^=\\n]*=\\s*\\{([\\s\\S]*?)\\}`, "gm");
const DICTIONARY_VALUE_RE = /&"(?:[^"\\]|\\.)*":\s*"((?:[^"\\]|\\.)*)"/g;

const SCENE_PROPERTIES = [
  "text",
  "display_name",
  "station_name",
  "idle_text",
  "dialog_text",
  "prompt_text",
  "title",
  "ok_button_text",
  "cancel_button_text",
  "placeholder_text",
  "tooltip_text",
  "accessibility_name",
  "accessibility_description",
  "pending_text",
  "completed_text",
  "save_block_reason",
];
const SCENE_RE = new RegExp(`^(?:${SCENE_PROPERTIES.join("|")}) = "((?:[^"\\\\]|\\\\.)*)"$`, "gm");

// Exported text whose default is shown when a scene or a resource does not set it.
const EXPORT_DEFAULT_RE = new RegExp(
  `^@export var (?:${[...SCENE_PROPERTIES, "description", "role", "activity"].join("|")})\\b[^=\\n]*=\\s*"((?:[^"\\\\]|\\\\.)*)"`,
  "gm",
);

// A literal assigned from code to a property that is translated when it is shown.
const ASSIGNED_TEXT_RE = new RegExp(
  `\\b(?:${SCENE_PROPERTIES.filter((name) => name !== "text" && name !== "title").join("|")}) = "((?:[^"\\\\]|\\\\.)*)"`,
  "g",
);

function decodeString(raw) {
  try {
    return JSON.parse(`"${raw}"`);
  } catch {
    return raw;
  }
}

// A foundation layer's tests (tiamat/core/test/, tiamat/modules/<m>/test/),
// which hold no text the player sees.
const TESTS_RE = /[\\/]tiamat[\\/](?:core|modules[\\/][^\\/]+)[\\/]test$/;

// Skips directories with a .gdignore, which Godot does not import either, and
// the foundation's tests.
function walk(directory, extension, files = []) {
  if (!fs.existsSync(directory) || fs.existsSync(path.join(directory, ".gdignore"))) return files;
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    const absolute = path.join(directory, entry.name);
    if (entry.isDirectory()) {
      if (!TESTS_RE.test(absolute)) walk(absolute, extension, files);
    } else if (entry.name.endsWith(extension)) {
      files.push(absolute);
    }
  }
  return files;
}

function readText(file) {
  return fs.readFileSync(file, "utf8").replace(/^﻿/, "");
}

// Collects every string literal that sits directly in the first argument of a
// translation call, so both branches of `"A" if ok else "B"` are found. Literals
// nested deeper (`tr(String(entry["title"]))`) are data lookups, not source text.
function firstArgumentLiterals(text, start) {
  const literals = [];
  let depth = 0;
  let index = start;
  while (index < text.length) {
    const char = text[index];
    if (char === '"') {
      let end = index + 1;
      while (end < text.length && text[end] !== '"') {
        end += text[end] === "\\" ? 2 : 1;
      }
      if (depth === 0) {
        literals.push(text.slice(index + 1, end));
      }
      index = end + 1;
      continue;
    }
    if (char === "(" || char === "[" || char === "{") {
      depth += 1;
    } else if (char === ")" || char === "]" || char === "}") {
      if (depth === 0) {
        break;
      }
      depth -= 1;
    } else if ((char === "," && depth === 0) || char === "\n") {
      break;
    }
    index += 1;
  }
  return literals;
}

function collectDialogueKeys(layer) {
  const keys = new Set();
  for (const file of walk(layer.root, ".dialogue")) {
    for (const rawLine of readText(file).split(/\r?\n/)) {
      const line = rawLine.trim();
      if (!line || line.startsWith("~") || line.startsWith("=>") || line.startsWith("#")) {
        continue;
      }
      if (line.startsWith("- ")) {
        keys.add(line.slice(2).trim());
        continue;
      }
      const match = /^[^:]+:\s*(.+)$/.exec(line);
      if (match) {
        keys.add(match[1].trim());
      }
    }
  }
  return keys;
}

// The raw texts of the dictionaries `re` finds in `text` (see TEXT_DICTIONARIES).
function dictionaryTexts(text, re) {
  const texts = [];
  for (const match of text.matchAll(re)) {
    for (const [, raw] of match[1].matchAll(DICTIONARY_VALUE_RE)) texts.push(raw);
  }
  return texts;
}

// Every string a layer holds, wherever it sits: the literals of its scripts
// (not StringNames, node paths or comments), the property values of its scenes
// and resources (not resource paths), and its dialogue lines. Text that travels
// as data, such as a season name or a fallback label, is found here although the
// translation calls never name it.
function layerLiterals(layer) {
  const literals = new Set([...collectDialogueKeys(layer), ...(layer.projectText || []), ...(layer.projectNames || [])]);
  const add = (raw) => {
    const value = decodeString(raw);
    if (value && !/^(?:res|uid|user):\/\//.test(value)) literals.add(value);
  };
  for (const file of walk(layer.root, ".gd")) {
    for (const line of readText(file).split(/\r?\n/)) {
      let index = 0;
      while (index < line.length && line[index] !== "#") {
        if (line[index] !== '"') {
          index += 1;
          continue;
        }
        let end = index + 1;
        while (end < line.length && line[end] !== '"') end += line[end] === "\\" ? 2 : 1;
        if (index === 0 || (line[index - 1] !== "&" && line[index - 1] !== "^")) add(line.slice(index + 1, end));
        index = end + 1;
      }
    }
  }
  for (const file of [...walk(layer.root, ".tscn"), ...walk(layer.root, ".tres")]) {
    const text = readText(file);
    for (const [, value] of text.matchAll(/^[\w/]+ = (.+)$/gm)) {
      for (const [, raw] of value.matchAll(/(?<![&^])"((?:[^"\\]|\\.)*)"/g)) add(raw);
    }
    dictionaryTexts(text, DATA_DICTIONARY_RE).forEach(add);
  }
  return literals;
}

// Text the core holds is translated by the core, text a module holds by a
// module, and only the rest by the game.
// The source text a layer shows: translation calls, exported defaults, scene
// text and the player-facing fields of its resources, such as a location's or
// a control's name.
function collectNonDialogueKeys(layer) {
  const keys = new Set(layer.projectText || []);
  const add = (raw) => {
    const value = decodeString(raw);
    if (value) {
      keys.add(value);
    }
  };
  for (const file of walk(layer.root, ".gd")) {
    const text = readText(file);
    for (const match of text.matchAll(CALL_RE)) {
      firstArgumentLiterals(text, match.index + match[0].length).forEach(add);
    }
    for (const match of text.matchAll(EXPORT_DEFAULT_RE)) {
      add(match[1]);
    }
    for (const match of text.matchAll(STAT_NAME_RE)) {
      add(match[1]);
    }
    for (const match of text.matchAll(PAGE_TITLE_RE)) {
      add(match[1]);
    }
    for (const match of text.matchAll(EXPORT_LIST_DEFAULT_RE)) {
      for (const [, raw] of match[1].matchAll(STRING_RE)) add(raw);
    }
    dictionaryTexts(text, EXPORT_DICTIONARY_DEFAULT_RE).forEach(add);
    for (const match of text.matchAll(ASSIGNED_TEXT_RE)) {
      // A layout of already translated parts ("%s\n%s") carries no words of its own.
      if (/\p{L}/u.test(match[1].replace(/%[-+0-9.]*[a-z]|\\[a-z]/g, ""))) {
        add(match[1]);
      }
    }
  }
  for (const file of walk(layer.root, ".tscn")) {
    const text = readText(file);
    for (const match of text.matchAll(SCENE_RE)) {
      add(match[1]);
    }
    dictionaryTexts(text, DATA_DICTIONARY_RE).forEach(add);
  }
  for (const file of walk(layer.root, ".tres")) {
    const text = readText(file);
    for (const match of text.matchAll(DATA_RE)) {
      add(match[1]);
    }
    dictionaryTexts(text, DATA_DICTIONARY_RE).forEach(add);
    for (const match of text.matchAll(DATA_LIST_RE)) {
      for (const [, raw] of match[1].matchAll(STRING_RE)) add(raw);
    }
  }
  return keys;
}

// The counts a layer's scripts name (`tr_n()`): singular -> plural.
function collectPluralKeys(layer) {
  const keys = new Map();
  for (const file of walk(layer.root, ".gd")) {
    for (const [, singular, plural] of readText(file).matchAll(PLURAL_CALL_RE)) {
      keys.set(decodeString(singular), decodeString(plural));
    }
  }
  return keys;
}

function poString(line, prefix) {
  try {
    return JSON.parse(line.slice(prefix.length));
  } catch {
    return undefined;
  }
}

// A catalog's entries, context and msgid -> msgstr. A plural entry's msgstr is
// its first form, or "" while any form its language has is empty; `plurals`
// holds each one's plural and forms, and `pluralForms` how many forms the
// header's Plural-Forms gives the language (0 without one).
function collectPoEntries(po) {
  const entries = new Map();
  entries.plurals = new Map();
  entries.pluralForms = 0;
  for (const block of fs.readFileSync(po, "utf8").split(/\r?\n\r?\n/)) {
    // Each field of the entry, with the quoted lines that continue it joined
    // on as Godot joins them: msgctxt, msgid, msgid_plural, msgstr, and the
    // plural forms msgstr[N] in `forms`.
    const fields = {};
    const forms = [];
    let more;
    for (const rawLine of block.split(/\r?\n/)) {
      const line = rawLine.trim();
      const field = /^(msgctxt|msgid_plural|msgid|msgstr)(?:\[(\d+)\])? (.*)$/.exec(line);
      if (field) {
        const text = poString(field[3], "");
        if (field[2] !== undefined) {
          const index = Number(field[2]);
          forms[index] = text;
          more = (next) => { if (forms[index] !== undefined) forms[index] += next; };
        } else {
          const name = field[1];
          fields[name] = text;
          more = (next) => { if (fields[name] !== undefined) fields[name] += next; };
        }
      } else if (line.startsWith('"') && more) {
        more(poString(line, "") ?? "");
      }
    }
    const context = fields.msgctxt ?? "";
    const { msgid, msgstr, msgid_plural: plural } = fields;
    if (msgid === "" && msgstr !== undefined) {
      const count = /Plural-Forms:\s*nplurals\s*=\s*(\d+)/.exec(msgstr);
      entries.pluralForms = count ? Number(count[1]) : 0;
    }
    if (msgid !== undefined && plural !== undefined) {
      const key = `${context}\u0000${msgid}`;
      entries.plurals.set(key, { plural, forms });
      entries.set(key, forms.length > 0 && forms.every((text) => text) ? forms[0] : "");
    } else if (msgid !== undefined && msgstr !== undefined) {
      entries.set(`${context}\u0000${msgid}`, msgstr);
    }
  }
  return entries;
}

// What is wrong with how the catalogs `available` translate the count
// `singular`/`plural`, or "" when one translates it with every form.
function pluralProblem(available, singular, plural) {
  const key = `\u0000${singular}`;
  const catalog = available.find((entries) => entries.has(key));
  if (!catalog) return `missing plural ${singular}`;
  const entry = catalog.plurals.get(key);
  if (!entry) return `"${singular}" is translated without its plural "${plural}"`;
  if (entry.plural !== plural) return `the plural of "${singular}" is "${plural}", not "${entry.plural}"`;
  if (catalog.pluralForms === 0) return `"${singular}" is in a catalog without a Plural-Forms header`;
  const filled = entry.forms.filter((text) => text).length;
  if (entry.forms.length !== catalog.pluralForms || filled !== catalog.pluralForms) {
    return `"${singular}" needs ${catalog.pluralForms} plural form(s), not ${filled}`;
  }
  return "";
}

// Every layer's text needs a non-empty entry, for every locale the game
// registers, in a registered catalog of that layer or of a layer below it.
// What is wrong with a second catalog's entry for `text` after `first`'s, each
// {res, layer, text: the translation}, or "": two layers of which neither is
// below the other (two modules that do not require each other) may each
// translate text both hold, alike; otherwise the lower one alone translates it.
function repeatProblem(first, second, text) {
  const related = first.layer === second.layer || first.layer.below.includes(second.layer.name) || second.layer.below.includes(first.layer.name);
  if (related) return `${second.res} repeats "${text}", which ${first.res} already translates`;
  return first.text === second.text ? "" : `${second.res} translates "${text}" otherwise than ${first.res} does`;
}

// The names `text` fills by name, in braces ("{interact}" for a control,
// `InputPrompts.name_controls()`; "{season}" in what an NPC says,
// `String.format()`), each once, in alphabetical order.
function namedPlaceholders(text) {
  return [...new Set([...text.matchAll(/\{([a-z0-9_]+)\}/g)].map((match) => match[1]))].sort();
}

// What is wrong with `translation` of `text` as a format, or "": Godot's `%`
// fills the placeholders in order and has no positions, so a translation
// keeps the kinds and the order of the text's ("以 %dg 购买了%s" for "Bought %s
// for %dg" puts the name where a number goes, and the toast fails); a name in
// braces is filled by its name, so a translation keeps each, in any order,
// and adds none ("按 {跳跃}" shows the braces and no key).
function placeholderProblem(text, translation) {
  if (!translation) return "";
  const wanted = placeholders(text);
  const found = placeholders(translation);
  if (wanted !== found) return `translates "${text}" with the placeholders "${found}", not "${wanted}" in that order: Godot's % fills them in order`;
  const named = namedPlaceholders(text);
  const kept = namedPlaceholders(translation);
  if (named.join() === kept.join()) return "";
  const braced = (names) => names.map((name) => `{${name}}`).join(" ") || "none";
  return `translates "${text}" naming ${braced(kept)} in braces, not ${braced(named)}: the game fills each by its name`;
}

// A Chinese or Japanese character: an ideograph (rare ones past the first
// plane too), kana, their punctuation or a full-width form.
const CJK = "[\\u2e80-\\u9fff\\uf900-\\ufaff\\uff00-\\uffef\\u{20000}-\\u{3134f}]";
// A mark of Latin punctuation written beside one.
const LATIN_MARK_RE = new RegExp(`${CJK} ?([,;:!?()])|([,;:!?()]) ?${CJK}`, "u");
// What is wrong with `translation` as text of `locale`, or "": Chinese and
// Japanese write their own punctuation, full-width ("，；：！？（）") and an
// ellipsis of their own, which a Latin mark beside their words breaks.
function punctuationProblem(locale, translation) {
  if (!translation || !/^(?:zh|ja)(?:_|$)/.test(locale)) return "";
  if (translation.includes("...")) return `writes "..." in "${translation}": write the ellipsis of ${locale}, "……"`;
  const mark = LATIN_MARK_RE.exec(translation);
  if (mark) return `writes "${mark[1] ?? mark[2]}" beside a ${locale} word in "${translation}": write the full-width mark`;
  return "";
}

function checkLocalization(game, { reportOnly = false } = {}) {
  const layers = textLayers(game);
  const catalogs = registeredCatalogs(game, layers);
  const locales = [...new Set(catalogs.map((catalog) => catalog.locale))].sort();
  const problems = [];
  const entries = new Map(catalogs.map((catalog) => [catalog, collectPoEntries(catalog.file)]));

  for (const layer of layers.filter((candidate) => !candidate.game)) {
    const shipped = shippedCatalogs(layer);
    for (const [locale, res] of shipped) {
      if (locales.includes(locale) && !catalogs.some((catalog) => catalog.res === res)) {
        problems.push(`games/${game.id}/project.godot must register ${res} in locale/translations`);
      }
    }
  }

  const literals = new Map(layers.map((layer) => [layer.name, layerLiterals(layer)]));
  for (const locale of locales) {
    const inLocale = catalogs.filter((catalog) => catalog.locale === locale);
    const owners = new Map();
    for (const catalog of inLocale) {
      const layer = layers.find((candidate) => candidate.name === catalog.layer);
      for (const key of entries.get(catalog).keys()) {
        if (key === "\u0000") continue; // the header
        const text = key.slice(key.indexOf("\u0000") + 1);
        const translation = { res: catalog.res, layer, text: JSON.stringify(entries.get(catalog).plurals.get(key) ?? entries.get(catalog).get(key)) };
        const plural = entries.get(catalog).plurals.get(key);
        for (const form of plural ? plural.forms : [entries.get(catalog).get(key)]) {
          const problem = placeholderProblem(text, form) || punctuationProblem(locale, form);
          if (problem) problems.push(`${catalog.res} ${problem}`);
        }
        if (!owners.has(key)) owners.set(key, translation);
        else {
          const problem = repeatProblem(owners.get(key), translation, text);
          if (problem) problems.push(problem);
        }
        const holders = layer.below
          .map((name) => layers.find((candidate) => candidate.name === name))
          .filter((candidate) => candidate && literals.get(candidate.name).has(text));
        const lowest = holders.filter((candidate) => !holders.some((other) => candidate.below.includes(other.name)));
        if (lowest.length > 0) problems.push(`${catalog.res} translates "${text}" of ${lowest.map((candidate) => candidate.name).join(" or ")}: move it to that layer's catalog`);
        else if (!literals.get(layer.name).has(text)) problems.push(`${catalog.res} translates "${text}", which no text of ${layer.name} holds`);
      }
    }
    let total = 0;
    for (const layer of layers) {
      const visible = new Set([layer.name, ...layer.below]);
      const available = inLocale.filter((catalog) => visible.has(catalog.layer)).map((catalog) => entries.get(catalog));
      const translated = (key) => available.some((catalog) => catalog.get(key));
      const plurals = collectPluralKeys(layer);
      total += plurals.size;
      for (const [singular, plural] of [...plurals].sort()) {
        const problem = pluralProblem(available, singular, plural);
        if (problem) problems.push(`${layer.name} (${locale}): ${problem}`);
      }
      const keys = [
        ...[...collectNonDialogueKeys(layer)].map((key) => [`\u0000${key}`, key]),
        ...[...collectDialogueKeys(layer)].map((key) => [`dialogue\u0000${key}`, `[dialogue] ${key}`]),
      ];
      total += keys.length;
      const missing = keys.filter(([key]) => !translated(key)).map(([, label]) => label).sort();
      for (const label of missing) problems.push(`${layer.name} (${locale}): missing ${label}`);
    }
    console.log(`${game.id} ${locale}: LOCALIZATION_SOURCE_KEYS=${total} in ${layers.length} layers, ${inLocale.length} catalogs`);
  }

  for (const problem of problems) console.log(`LOCALIZATION_PROBLEM: ${problem}`);
  console.log(`${game.id}: LOCALIZATION_PROBLEMS=${problems.length}`);
  return problems.length > 0 && !reportOnly ? 1 : 0;
}

module.exports = { checkLocalization, collectDialogueKeys, collectNonDialogueKeys, collectPluralKeys, collectPoEntries, layerLiterals, placeholderProblem, punctuationProblem, repeatProblem, textLayers };

if (require.main === module) {
  main(() => {
    const { values } = parseToolArgs({
      options: { game: { type: "string", multiple: true }, "report-only": { type: "boolean", default: false } },
    });
    let failed = 0;
    for (const game of resolveGames(values.game || [])) {
      console.log(`== ${game.id}`);
      failed += checkLocalization(game, { reportOnly: values["report-only"] });
    }
    return failed > 0 ? 1 : 0;
  });
}
