const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const { rootPath } = require("./lib/common");
const { DESKTOP_SIZES, PAD_STYLES, PHONE_SIZES, keepPictures, padStyle, parseSizes, shotName, tourArgs } = require("./screenshot");

test("a window size list reads as widths and heights, and a wrong one is named", () => {
  assert.deepEqual(parseSizes(" 1200x540, 960X720 ,"), [
    { width: 1200, height: 540 },
    { width: 960, height: 720 },
  ]);
  assert.equal(parseSizes(DESKTOP_SIZES).length, 1);
  assert.deepEqual(
    parseSizes(PHONE_SIZES).map((size) => (size.width / size.height).toFixed(2)),
    ["2.22", "1.78", "1.33"],
    "a wide phone, a narrow one and a tablet",
  );
  assert.throws(() => parseSizes("1200*540"), /--size '1200\*540' is not a window size/);
  assert.throws(() => parseSizes("100x50"), /outside 160x120/);
  assert.throws(() => parseSizes(" , "), /names no window size/);
});

test("the pictures of a size are named for it, and the tour is told where to save them", () => {
  const size = { width: 960, height: 720 };
  assert.equal(shotName(size, true), "phone-960x720");
  assert.equal(shotName(size, false), "desktop-960x720");
  const args = tourArgs({ project: "/p", size, out: "/o", phone: true, pages: true, title: true, use: true, places: true, locale: "zh_CN", seconds: "5" });
  assert.deepEqual(args.slice(args.indexOf("--")), ["--", "--out=/o", "--name=phone-960x720", "--size=960x720", "--touch", "--pages", "--title", "--use", "--places", "--locale=zh_CN", "--seconds=5"]);
  assert.equal(args[args.indexOf("--resolution") + 1], "960x720");
  assert.deepEqual(tourArgs({ project: "/p", size, out: "/o", phone: false }).slice(-4), ["--", "--out=/o", "--name=desktop-960x720", "--size=960x720"]);
  const script = args[args.indexOf("-s") + 1];
  assert.ok(fs.existsSync(rootPath(script.replace("res://", ""))), `${script} is the foundation's`);
  const tour = fs.readFileSync(rootPath(script.replace("res://", "")), "utf8");
  for (const option of ["out", "name", "size", "touch", "pad", "pages", "title", "use", "places", "locale", "seconds"]) {
    assert.match(tour, new RegExp(`--${option}\\b`), `the tour reads --${option}`);
  }
});

test("a gamepad's pictures are named for it, and the tour plays on it", () => {
  const size = { width: 1280, height: 800 };
  assert.equal(shotName(size, false, "playstation"), "pad-playstation-1280x800");
  const args = tourArgs({ project: "/p", size, out: "/o", phone: false, pad: "nintendo" });
  assert.deepEqual(args.slice(args.indexOf("--")), ["--", "--out=/o", "--name=pad-nintendo-1280x800", "--size=1280x800", "--pad=nintendo"]);
  assert.equal(padStyle("XBOX", false), "xbox", "any case");
  assert.equal(padStyle(undefined, true), "", "none asked");
  assert.throws(() => padStyle("sega", false), /--pad 'sega' is not one of xbox, playstation, nintendo/);
  assert.throws(() => padStyle("", true), /--pad '' is not one of/, "--pad= names no gamepad, and is no touchscreen either");
  assert.throws(() => padStyle("xbox", true), /take one/);
  const service = fs.readFileSync(rootPath("tiamat", "core", "input", "input_prompt_service.gd"), "utf8");
  for (const style of PAD_STYLES) assert.match(service, new RegExp(`enum GamepadStyle \\{[^}]*\\b${style.toUpperCase()}\\b`), `the service knows ${style}`);
  assert.match(fs.readFileSync(rootPath("tiamat", "core", "test", "screen_tour.gd"), "utf8"), /_set_using_gamepad/, "the tour plays on the gamepad");
});

test("only the pictures a run saved are its own, and an earlier one it did not take stays", () => {
  const scratch = rootPath("artifacts", "screenshot-test", `${process.pid}-${Date.now()}`);
  try {
    const [taken, folder] = ["taken", "out"].map((name) => path.join(scratch, name));
    fs.mkdirSync(taken, { recursive: true });
    fs.mkdirSync(folder, { recursive: true });
    fs.writeFileSync(path.join(folder, "phone-960x720-play.png"), "old play");
    fs.writeFileSync(path.join(folder, "phone-960x720-pause.png"), "old pause");
    fs.writeFileSync(path.join(taken, "phone-960x720-play.png"), "new play");
    assert.deepEqual(keepPictures(taken, folder), [path.join(folder, "phone-960x720-play.png")], "the pause picture is not this run's");
    assert.equal(fs.readFileSync(path.join(folder, "phone-960x720-play.png"), "utf8"), "new play");
    assert.equal(fs.readFileSync(path.join(folder, "phone-960x720-pause.png"), "utf8"), "old pause");
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
});
