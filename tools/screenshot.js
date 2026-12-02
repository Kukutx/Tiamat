// Takes pictures of one game as a player sees it, to check a layout without a
// device: for each window size of --size (WxH, comma separated; 1280x720, or
// with --phone a wide phone, a narrow phone and a tablet) it starts a new
// game in a window that size and saves a picture of play and one of the
// pause menu (where the game has one) as <phone|desktop>-<W>x<H>-play.png and
// -pause.png in --out (artifacts/<id>/screenshots/ by default); --pages adds
// the settings (-settings.png) and their own pages (-settings-<page>.png:
// accessibility, the controls), and each page of the pause menu
// (-page-<id>.png: the bestiary, the bonuses, ...), and --title the game's
// main scene, its title screen, before the game starts (-title.png), and
// --use each thing of the first place the player can use, one at a time, with
// a picture of what one opens that takes the controls (-use-<thing>.png: a
// shop, a chest, a talk; a way elsewhere is left unused), and --places each
// other place of the game, travelled to one by one (-place-<location>.png;
// with --use, its things too: -<location>-use-<thing>.png). --phone
// plays on a touchscreen, so the touch controls show, in the game's phone view
// where it names one; --pad <xbox|playstation|nintendo> plays on that
// gamepad, so the prompts name its buttons (pad-<style>-<W>x<H>-*.png);
// --locale <locale> shows the game in that language;
// --seconds <n> waits longer after the game arrives in its first place (3).
// Each wait in a place prints what its frames cost there (its nodes' own work
// each frame and physics step, on average and at worst; not the drawing), so a
// slow place shows.
// It imports the game first, every time (a few seconds), so scripts and
// classes added since its last import (a pull, another branch) are known to
// the run; on Linux without a display it runs Godot under xvfb-run. The game's saves and the
// player's settings stay as they were.
const fs = require("node:fs");
const path = require("node:path");
const { linkGame } = require("./link");
const { fail, importProject, main, parseToolArgs, removeRecursive, resolveGodotBin, rootPath, runGodotStep } = require("./lib/common");
const { gamePath, resolveGame } = require("./lib/games");

const DESKTOP_SIZES = "1280x720";
// A wide phone (20:9), a narrow one (16:9) and a tablet (4:3).
const PHONE_SIZES = "1200x540,960x540,960x720";
const TOUR_SCRIPT = "res://tiamat/core/test/screen_tour.gd";
// The gamepads --pad plays on, as InputPromptService.GamepadStyle names them.
const PAD_STYLES = ["xbox", "playstation", "nintendo"];

// The window sizes `text` lists ("1200x540,960x720"), each as { width, height }.
function parseSizes(text) {
  const sizes = String(text)
    .split(",")
    .map((part) => part.trim())
    .filter((part) => part.length > 0)
    .map((part) => {
      const match = /^(\d+)x(\d+)$/i.exec(part);
      if (!match) fail(`--size '${part}' is not a window size such as 1280x720.`);
      const [width, height] = [Number(match[1]), Number(match[2])];
      if (width < 160 || height < 120 || width > 7680 || height > 4320) {
        fail(`--size '${part}' is outside 160x120 to 7680x4320.`);
      }
      return { width, height };
    });
  if (sizes.length === 0) fail("--size names no window size.");
  return sizes;
}

// What the pictures of one window size are called: <kind>-<W>x<H>, the kind
// being the device played on.
function shotName(size, phone, pad = "") {
  const kind = phone ? "phone" : pad ? `pad-${pad}` : "desktop";
  return `${kind}-${size.width}x${size.height}`;
}

// The gamepad `pad` names for --pad, or "" when --pad is not given
// (`undefined`); fails on one the tour does not know, an empty one among
// them, or with --phone, a touchscreen.
function padStyle(pad, phone) {
  if (pad === undefined) return "";
  const style = String(pad).toLowerCase();
  if (!PAD_STYLES.includes(style)) fail(`--pad '${pad}' is not one of ${PAD_STYLES.join(", ")}.`);
  if (phone) fail("--pad plays on a gamepad and --phone on a touchscreen: take one.");
  return style;
}

// The Godot arguments that take the pictures of one window size.
function tourArgs({ project, size, out, phone, pad = "", pages, title, use, places, locale, seconds }) {
  const args = ["--path", project, "--resolution", `${size.width}x${size.height}`, "--audio-driver", "Dummy", "-s", TOUR_SCRIPT, "--"];
  args.push(`--out=${out}`, `--name=${shotName(size, phone, pad)}`, `--size=${size.width}x${size.height}`);
  if (phone) args.push("--touch");
  if (pad) args.push(`--pad=${pad}`);
  if (pages) args.push("--pages");
  if (title) args.push("--title");
  if (use) args.push("--use");
  if (places) args.push("--places");
  if (locale) args.push(`--locale=${locale}`);
  if (seconds !== undefined) args.push(`--seconds=${seconds}`);
  return args;
}

// Copies the pictures a run saved in `taken` into `folder`, over the earlier
// ones of the same name, and returns where they now are; a picture the run
// did not save (a pause menu the game lacks) keeps its earlier copy, which is
// not this run's.
function keepPictures(taken, folder) {
  const kept = [];
  for (const name of fs.readdirSync(taken).filter((file) => file.endsWith(".png")).sort()) {
    const picture = path.join(folder, name);
    fs.copyFileSync(path.join(taken, name), picture);
    kept.push(picture);
  }
  return kept;
}

// How to start Godot here: under xvfb-run, with a screen a little larger than
// the window, on Linux without a display; else as it is.
function windowCommand(godotBin, args, size) {
  if (process.platform !== "linux" || process.env.DISPLAY || process.env.WAYLAND_DISPLAY) {
    return { command: godotBin, args };
  }
  const onPath = (process.env.PATH || "").split(path.delimiter).some((folder) => folder && fs.existsSync(path.join(folder, "xvfb-run")));
  if (!onPath) {
    fail("There is no display to open the game's window in, and no xvfb-run to make one.");
  }
  return { command: "xvfb-run", args: ["-a", "-s", `-screen 0 ${size.width + 64}x${size.height + 64}x24`, godotBin, ...args] };
}

async function takeScreenshots({ game, sizes, phone = false, pad, pages = false, title = false, use = false, places = false, locale = "", seconds, out, godotBin }) {
  const style = padStyle(pad, phone);
  const godot = resolveGodotBin(godotBin);
  const project = gamePath(game);
  const folder = path.resolve(out || rootPath("artifacts", game.id, "screenshots"));
  if (seconds !== undefined && !(Number(seconds) >= 0)) fail(`--seconds '${seconds}' is not a number of seconds.`);
  fs.mkdirSync(folder, { recursive: true });
  linkGame(game);
  // An import left from older files would not know a class added since and
  // fail the run on a parse error, so it imports each time.
  await importProject(godot, project, `${game.id}: import`);
  const saved = [];
  for (const size of sizes) {
    const name = shotName(size, phone, style);
    // Each size's pictures are saved first in a new folder of their own
    // (under artifacts/, where a tool may delete), so a picture of --out is
    // this run's only if this run saved it, and a run that fails leaves the
    // last pictures as they were.
    const staging = rootPath("artifacts", game.id, "screenshots-taking");
    fs.mkdirSync(staging, { recursive: true });
    const taken = fs.mkdtempSync(path.join(staging, `${name}-`));
    try {
      const { command, args } = windowCommand(godot, tourArgs({ project, size, out: taken, phone, pad: style, pages, title, use, places, locale, seconds }), size);
      await runGodotStep(command, `${game.id}: screenshots ${name}`, args);
      if (!fs.existsSync(path.join(taken, `${name}-play.png`))) fail(`${game.id}: ${name}-play.png was not saved.`);
      // A game with no pause menu has no picture of it; the tour fails where
      // one does not open.
      saved.push(...keepPictures(taken, folder));
    } finally {
      removeRecursive(taken);
    }
  }
  console.log("");
  console.log(`Saved ${saved.length} picture(s) of ${game.id}:`);
  for (const picture of saved) console.log(`  ${path.relative(process.cwd(), picture) || picture}`);
  return saved;
}

module.exports = { DESKTOP_SIZES, PAD_STYLES, PHONE_SIZES, keepPictures, padStyle, parseSizes, shotName, takeScreenshots, tourArgs };

if (require.main === module) {
  main(async () => {
    const { values } = parseToolArgs({
      options: {
        game: { type: "string" },
        size: { type: "string" },
        phone: { type: "boolean", default: false },
        pad: { type: "string" },
        pages: { type: "boolean", default: false },
        title: { type: "boolean", default: false },
        use: { type: "boolean", default: false },
        places: { type: "boolean", default: false },
        locale: { type: "string" },
        seconds: { type: "string" },
        out: { type: "string" },
        "godot-bin": { type: "string" },
      },
    });
    await takeScreenshots({
      game: resolveGame(values.game),
      sizes: parseSizes(values.size || (values.phone ? PHONE_SIZES : DESKTOP_SIZES)),
      phone: values.phone,
      pad: values.pad,
      pages: values.pages,
      title: values.title,
      use: values.use,
      places: values.places,
      locale: values.locale,
      seconds: values.seconds,
      out: values.out,
      godotBin: values["godot-bin"],
    });
  });
}
