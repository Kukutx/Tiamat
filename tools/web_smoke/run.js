const fs = require("node:fs");
const http = require("node:http");
const path = require("node:path");
const { parseArgs } = require("node:util");
const { chromium, devices } = require("playwright");

const { artifactsPath, buildPath, gameName, projectSetting, resolveGame } = require("../lib/games");
const { gameViews, installsAsWebApp, webAppOrientation } = require("../lib/project");

// The game comes from --game <id>, else TIAMAT_GAME, else is the only
// registered one: npm run --prefix tools/web_smoke smoke:web -- --game <id>
const { values: options } = parseArgs({ options: { game: { type: "string" } } });
const game = resolveGame(options.game);
const artifactDir = artifactsPath(game, "web-smoke");
const viewportProfiles = [
  { name: "720p-16x9", width: 1280, height: 720 },
  { name: "xga-4x3", width: 1024, height: 768 },
  { name: "ultrawide-21x9", width: 2560, height: 1080 },
  { name: "small-desktop-4x3", width: 800, height: 600 },
];
// A browser on an Android phone, played by touch: held sideways, then
// upright. The engine names it web_android there, so the game shows the view
// it names for phones, at the phone's own pixels.
const phone = devices["Pixel 7 landscape"];
const phoneProfiles = [
  { name: "phone-sideways", ...phone.viewport },
  { name: "phone-upright", ...devices["Pixel 7"].viewport },
];
const views = gameViews(game);
// The way the game turns a phone while it fills the screen: "landscape",
// "portrait", or none for a game held any way up.
const held = ["", "landscape", "portrait"][webAppOrientation(projectSetting(game, "display", "window/handheld/orientation"))];
const webRoot = buildPath(game, "web");
const host = "127.0.0.1";
const port = Number(process.env.TIAMAT_WEB_PORT || 8123);
// Once set, the server gives the game's service worker as a newer export's
// would be: its cache version begins with this.
let newerWorker = null;
const WORKER = "index.service.worker.js";

const mimeTypes = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".wasm": "application/wasm",
  ".pck": "application/octet-stream",
  ".png": "image/png",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".json": "application/json; charset=utf-8",
};

function createStaticServer() {
  if (!fs.existsSync(path.join(webRoot, "index.html"))) {
    throw new Error(
      `Web export is missing: ${path.join(webRoot, "index.html")}`,
    );
  }

  const server = http.createServer((request, response) => {
    try {
      const requestUrl = new URL(request.url || "/", `http://${host}:${port}`);
      const relative = decodeURIComponent(
        requestUrl.pathname === "/" ? "/index.html" : requestUrl.pathname,
      );
      const normalized = path.normalize(relative).replace(/^([/\\])+/, "");
      const filePath = path.resolve(webRoot, normalized);

      if (!filePath.startsWith(webRoot + path.sep) && filePath !== webRoot) {
        response.writeHead(403);
        response.end("Forbidden");
        return;
      }
      if (!fs.existsSync(filePath) || !fs.statSync(filePath).isFile()) {
        response.writeHead(404);
        response.end("Not found");
        return;
      }

      if (newerWorker && normalized === WORKER) {
        const body = Buffer.from(fs.readFileSync(filePath, "utf8").replace("const CACHE_VERSION = '", `const CACHE_VERSION = '${newerWorker}`), "utf8");
        response.writeHead(200, { "Content-Length": body.length, "Content-Type": mimeTypes[".js"], "Cache-Control": "no-store" });
        response.end(request.method === "HEAD" ? undefined : body);
        return;
      }

      const stat = fs.statSync(filePath);
      const contentType =
        mimeTypes[path.extname(filePath).toLowerCase()] ||
        "application/octet-stream";
      const range = request.headers.range;

      if (range) {
        const match = /^bytes=(\d*)-(\d*)$/.exec(range);
        if (!match) {
          response.writeHead(416, { "Content-Range": `bytes */${stat.size}` });
          response.end();
          return;
        }
        const start = match[1] ? Number(match[1]) : 0;
        const end = match[2] ? Number(match[2]) : stat.size - 1;
        if (start < 0 || end >= stat.size || start > end) {
          response.writeHead(416, { "Content-Range": `bytes */${stat.size}` });
          response.end();
          return;
        }
        response.writeHead(206, {
          "Accept-Ranges": "bytes",
          "Content-Range": `bytes ${start}-${end}/${stat.size}`,
          "Content-Length": end - start + 1,
          "Content-Type": contentType,
          "Cache-Control": "no-store",
        });
        if (request.method === "HEAD") {
          response.end();
        } else {
          fs.createReadStream(filePath, { start, end }).pipe(response);
        }
        return;
      }

      response.writeHead(200, {
        "Content-Length": stat.size,
        "Content-Type": contentType,
        "Cache-Control": "no-store",
        "Accept-Ranges": "bytes",
      });
      if (request.method === "HEAD") {
        response.end();
      } else {
        fs.createReadStream(filePath).pipe(response);
      }
    } catch (error) {
      response.writeHead(500);
      response.end("Server error");
      console.error(error);
    }
  });

  return new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(port, host, () => resolve(server));
  });
}

async function main() {
  fs.mkdirSync(artifactDir, { recursive: true });

  let server = null;
  const externalUrl = process.env.TIAMAT_WEB_URL;
  const url = externalUrl || `http://${host}:${port}/index.html`;
  if (!externalUrl) {
    server = await createStaticServer();
  }

  const browser = await chromium.launch({ headless: true });
  // A phone's browser lets a page in view keep the screen on; headless
  // Chromium asks for the permission.
  const page = await browser.newPage({
    viewport: {
      width: viewportProfiles[0].width,
      height: viewportProfiles[0].height,
    },
    permissions: ["screen-wake-lock"],
  });
  // Every frame the page asks for, the engine's from its first on, runs
  // through this, which holds it instead while window.tiamatFramesHeld is a
  // list, as a hidden page runs none (hidePage): a frame asked for before the
  // page hid as well, which runs after.
  await page.addInitScript(() => {
    const request = window.requestAnimationFrame.bind(window);
    window.tiamatFramesHeld = null;
    window.tiamatFramesRun = 0;
    window.requestAnimationFrame = (callback) =>
      request((time) => {
        if (window.tiamatFramesHeld) {
          window.tiamatFramesHeld.push(callback);
          return;
        }
        window.tiamatFramesRun += 1;
        callback(time);
      });
  });
  const consoleErrors = [];
  const pageErrors = [];
  const failedRequests = [];
  const benignAbortedRequests = [];
  const diagnostics = new Map();
  const events = new Map();

  // Records what fails on `target`, its startup diagnostic under `name` and
  // the events of every diagnostic it prints (each start of the game again).
  function watch(target, name) {
    events.set(name, []);
    target.on("console", (message) => {
      if (message.type() === "error") consoleErrors.push(message.text());
      const diagnostic = /^TIAMAT_DIAGNOSTIC (\{.*\})$/.exec(message.text());
      if (diagnostic) {
        try {
          const payload = JSON.parse(diagnostic[1]);
          events.get(name).push(payload);
          if (payload.event === "startup" && !diagnostics.has(name)) diagnostics.set(name, payload);
        } catch {
          // A line JSON cannot read names no view; the check below says so.
        }
      }
    });
    target.on("pageerror", (error) => pageErrors.push(String(error)));
    target.on("requestfailed", (request) => {
      const errorText = request.failure()?.errorText || "failed";
      const requestUrl = request.url();
      // Godot's Web loader may cancel an initial core-asset request after
      // issuing a replacement range request. Chromium can also report the
      // explicit HEAD probes below as aborted after the 200 response is already
      // available to fetch(). Only these exact resources are eligible; their
      // final HTTP status is still asserted below.
      if (
        errorText === "net::ERR_ABORTED" &&
        [
          "index.js",
          "index.wasm",
          "index.pck",
          "BUILD_INFO.json",
          "THIRD_PARTY_NOTICES.md",
          "licenses/GODOT_LICENSE.txt",
          "licenses/GODOT_VERSION.txt",
        ].some((asset) => requestUrl.endsWith(asset))
      ) {
        benignAbortedRequests.push(requestUrl);
        return;
      }
      failedRequests.push(`${requestUrl} :: ${errorText}`);
    });
  }
  watch(page, "computer");

  // Waits up to `timeout` milliseconds on `target` until `name` has printed
  // `count` diagnostics of `event`; whether it has.
  async function waitForEvent(target, name, event, count = 1, timeout = 60000) {
    const seen = () => events.get(name).filter((entry) => entry.event === event).length >= count;
    for (let waited = 0; waited < timeout && !seen(); waited += 500) await target.waitForTimeout(500);
    return seen();
  }

  // Whether `target` (`name`) plays: at once, or after Enter, pressed up to
  // three times as a player finds the way in (a title whose first button
  // opens its saves takes two).
  async function playFromTitle(target, name) {
    for (let presses = 0; presses <= 3; presses += 1) {
      if (await waitForEvent(target, name, "play_started", 1, presses === 0 ? 3000 : 8000)) return true;
      if (presses < 3) await target.keyboard.press("Enter");
    }
    return false;
  }

  // What the game's Fullscreen setting followed on `target` (`name`) as the
  // page filled the screen, as a click on that setting asks, and then left
  // it, as the browser's Escape does: "on" and "off" where the game offers a
  // full screen of its own.
  async function followFullscreen(target, name, timeout) {
    await target.evaluate(() => document.querySelector("canvas").requestFullscreen());
    await waitForEvent(target, name, "fullscreen_followed", 1, timeout);
    await target.evaluate(() => document.fullscreenElement && document.exitFullscreen());
    await waitForEvent(target, name, "fullscreen_followed", 2, timeout);
    return events.get(name).filter((entry) => entry.event === "fullscreen_followed").map((entry) => entry.details);
  }

  // What `target` (`name`) does as its page hides, as a phone hides a page it
  // may then close unseen, and runs no frame: whether the game saved then
  // (`saved`), what the browser answered to writing its files to storage
  // (`flushed`), whether the browser's storage holds a save written since the
  // page hid (`stored`), how many frames the engine asked for meanwhile, which
  // did not run (`held`), and how many ran (`ran`, none unless the hold
  // failed). The page shows again after. `target` holds its frames through
  // the page's init script above.
  async function hidePage(target, name, timeout) {
    const since = await target.evaluate(() => {
      window.tiamatFramesHeld = [];
      window.tiamatFramesHidden = window.tiamatFramesRun;
      Object.defineProperty(document, "visibilityState", { configurable: true, get: () => "hidden" });
      const hidden = Date.now();
      document.dispatchEvent(new Event("visibilitychange"));
      return hidden;
    });
    const details = (event) => events.get(name).find((entry) => entry.event === event)?.details ?? null;
    await waitForEvent(target, name, "saves_flushed", 1, timeout);
    const stored = await target.evaluate(
      ([after, wait]) =>
        new Promise((resolve) => {
          setTimeout(() => resolve(false), wait);
          const request = indexedDB.open("/userfs");
          request.onerror = () => resolve(false);
          request.onsuccess = () => {
            let newest = 0;
            let cursor;
            try {
              cursor = request.result.transaction("FILE_DATA", "readonly").objectStore("FILE_DATA").openCursor();
            } catch {
              resolve(false);
              return;
            }
            cursor.onerror = () => resolve(false);
            cursor.onsuccess = () => {
              const entry = cursor.result;
              if (!entry) {
                resolve(newest >= after);
                return;
              }
              if (/\/saves\/[^/]+\.json$/.test(String(entry.key))) newest = Math.max(newest, new Date(entry.value.timestamp).getTime());
              entry.continue();
            };
          };
        }),
      [since, timeout],
    );
    // The engine asks for its next frame each frame, and that one comes to
    // the wrapper within a frame's time; a save that answered at once leaves
    // that little time before the page shows again.
    await target.waitForFunction(() => window.tiamatFramesHeld.length > 0, null, { polling: 50, timeout: 2000 }).catch(() => {});
    const frames = await target.evaluate(() => {
      const held = window.tiamatFramesHeld;
      const ran = window.tiamatFramesRun - window.tiamatFramesHidden;
      window.tiamatFramesHeld = null;
      delete document.visibilityState;
      for (const callback of held) window.requestAnimationFrame(callback);
      document.dispatchEvent(new Event("visibilitychange"));
      return { held: held.length, ran };
    });
    return { saved: details("page_hidden"), flushed: details("saves_flushed"), stored, ...frames };
  }

  // The names of what the service worker keeps, by cache: {cache: [file]}.
  const keptFiles = (target) =>
    target.evaluate(async () => {
      const kept = {};
      for (const key of await caches.keys()) {
        kept[key] = (await (await caches.open(key)).keys()).map((request) => new URL(request.url).pathname.split("/").pop());
      }
      return kept;
    });

  // A game that installs as an app (a progressive web app, which its Web
  // preset turns on): its manifest names the game, how it opens and its icons; once
  // the game has started, its service worker takes the next visit over and
  // keeps what that visit loads, and the visit after that starts the game
  // with no network at all, as a phone on a plane or a train would. Opened
  // as an app, it asks the browser to keep its saves. Then a
  // newer version is out (the server's worker changes, as a new export's
  // does): the title of the next visit asks to update, and Enter opens the
  // page again in it, even offline, its worker keeping only the newer
  // version.
  async function checkInstalled() {
    const failures = [];
    const context = await browser.newContext({ viewport: { width: viewportProfiles[0].width, height: viewportProfiles[0].height } });
    try {
      const first = await context.newPage();
      watch(first, "first visit");
      await first.goto(url, { waitUntil: "load", timeout: 60000 });
      await first.waitForSelector("canvas", { state: "visible", timeout: 60000 });
      const manifest = await first.evaluate(async () => {
        const link = document.querySelector('link[rel="manifest"]');
        if (!link) return null;
        const body = await (await fetch(link.href, { cache: "no-store" })).json();
        const icons = [];
        for (const icon of body.icons || []) {
          icons.push({ ...icon, status: (await fetch(new URL(icon.src, link.href), { cache: "no-store" })).status });
        }
        // Where the installed app opens, as its manifest names it.
        const start = body.start_url ? new URL(body.start_url, link.href).href : location.href;
        return { ...body, icons, start };
      });
      if (!manifest) failures.push("the page links no manifest");
      else {
        if (manifest.name !== gameName(game)) failures.push(`the manifest names ${manifest.name}, not ${gameName(game)}`);
        if (!["fullscreen", "standalone"].includes(manifest.display)) failures.push(`the installed game opens in ${manifest.display}, with the browser's bars`);
        const sizes = manifest.icons.map((icon) => icon.sizes);
        for (const size of ["144x144", "180x180", "512x512"]) {
          if (!sizes.includes(size)) failures.push(`the manifest has no ${size} icon`);
        }
        for (const icon of manifest.icons) if (icon.status !== 200) failures.push(`icon ${icon.src} returned HTTP ${icon.status}`);
      }
      const worker = await first.evaluate(() =>
        Promise.race([
          navigator.serviceWorker.ready.then((registration) => Boolean(registration.active)),
          new Promise((resolve) => setTimeout(() => resolve(false), 30000)),
        ]),
      );
      if (!worker) {
        failures.push("no service worker is active after the game started");
        return { manifest, failures };
      }
      // Later visits open the installed app: its start page, which the worker
      // keeps, whatever page the game was first opened from, filling the
      // screen as the home screen opens it (display-mode: fullscreen). A
      // game in a tab leaves its saves to the browser; an installed one asks
      // the browser to keep them.
      const start = manifest?.start || url;
      await waitForEvent(first, "first visit", "startup", 1, 30000);
      await first.close();
      if (events.get("first visit").some((entry) => entry.event === "saves_kept")) failures.push("the game in a browser tab asks the browser to keep its saves");
      await context.addInitScript(() => {
        const media = window.matchMedia.bind(window);
        window.matchMedia = (query) => (/display-mode:\s*fullscreen/.test(query) ? { matches: true, media: query, onchange: null, addListener() {}, removeListener() {}, addEventListener() {}, removeEventListener() {}, dispatchEvent: () => false } : media(query));
      });
      // The next visit, through the worker, which keeps what it loads.
      const second = await context.newPage();
      watch(second, "second visit");
      await second.goto(start, { waitUntil: "load", timeout: 60000 });
      await second.waitForSelector("canvas", { state: "visible", timeout: 60000 });
      let kept = [];
      for (let waited = 0; waited < 60000; waited += 1000) {
        kept = Object.values(await keptFiles(second)).flat();
        if (["index.html", "index.js", "index.wasm", "index.pck"].every((name) => kept.includes(name))) break;
        await second.waitForTimeout(1000);
      }
      await waitForEvent(second, "second visit", "saves_kept", 1, 10000);
      const savesKept = events.get("second visit").find((entry) => entry.event === "saves_kept")?.details ?? null;
      if (!["kept", "best_effort"].includes(savesKept)) failures.push("the installed game does not ask the browser to keep its saves");
      await second.close();
      for (const name of ["index.html", "index.js", "index.wasm", "index.pck"]) {
        if (!kept.includes(name)) failures.push(`the service worker keeps no ${name} after the second visit`);
      }
      await context.setOffline(true);
      const offline = await context.newPage();
      watch(offline, "offline");
      await offline.goto(start, { waitUntil: "load", timeout: 60000 });
      await offline.waitForSelector("canvas", { state: "visible", timeout: 60000 });
      for (let waited = 0; waited < 30000 && !diagnostics.has("offline"); waited += 500) await offline.waitForTimeout(500);
      const startup = diagnostics.get("offline");
      if (!startup) failures.push("the game does not start with no network once installed");
      else if (startup.view !== views.computer) failures.push(`offline the game shows the view ${startup.view}, not ${views.computer}`);
      await offline.screenshot({ path: path.join(artifactDir, "web-export-offline.png") });
      await offline.close();
      await context.setOffline(false);
      // A game served from elsewhere (TIAMAT_WEB_URL) gets no newer version.
      const update = server ? await checkUpdate(context, start, failures) : null;
      return { manifest, kept, savesKept, offlineStartup: startup || null, update, failures };
    } finally {
      await context.close();
    }
  }

  // The visit after a newer version is out (to `start`, the installed app's
  // start page): the old version opens, its title asks to update once the
  // browser has the whole newer one, and Enter (the question's Update), with
  // the network cut, opens this page again in it while another page of the
  // game plays on.
  async function checkUpdate(context, start, failures) {
    newerWorker = "newer-";
    // Opened by the site's own address, which the worker keeps no page by.
    const site = new URL("./", start).href;
    const page = await context.newPage();
    watch(page, "update");
    await page.goto(site, { waitUntil: "load", timeout: 60000 });
    await page.waitForSelector("canvas", { state: "visible", timeout: 60000 });
    if (!(await waitForEvent(page, "update", "update_offered"))) {
      failures.push("the title does not offer the newer version");
      await page.close();
      return { offered: false };
    }
    await page.screenshot({ path: path.join(artifactDir, "web-export-update.png") });
    // Another page of the game, in play there, keeps playing the version it
    // opened; and the newer version, kept whole before it waits, takes over
    // with no network.
    const other = await context.newPage();
    watch(other, "other page");
    await other.goto(start, { waitUntil: "load", timeout: 60000 });
    const otherStarted = await waitForEvent(other, "other page", "startup");
    if (!otherStarted) failures.push("another page of the game does not start");
    await context.setOffline(true);
    await page.bringToFront();
    await page.keyboard.press("Enter");
    const reopened = await waitForEvent(page, "update", "startup", 2);
    if (!reopened) failures.push("the game does not open again in its newer version after Update with no network");
    else if (page.url() !== start) failures.push(`after Update the game opens on ${page.url()}, not on ${start}`);
    await page.waitForTimeout(3000);
    const otherStarts = events.get("other page").filter((entry) => entry.event === "startup").length;
    if (otherStarted && otherStarts !== 1) failures.push("updating on one page opens another page of the game again");
    const kept = reopened ? await keptFiles(page) : {};
    const caches = Object.keys(kept);
    if (reopened && (caches.length !== 1 || !caches[0].includes(newerWorker))) {
      failures.push(`after the update the worker keeps ${caches.join(", ") || "nothing"}, not the newer version alone`);
    }
    const opensOn = page.url();
    await context.setOffline(false);
    await other.close();
    await page.close();
    return { offered: true, site, reopened, opensOn, otherStarts, caches };
  }

  // The canvas on `target` as its window shows it.
  const measure = (target) =>
    target.evaluate(() => {
      const canvas = document.querySelector("canvas");
      const rect = canvas?.getBoundingClientRect();
      return {
        innerWidth: window.innerWidth,
        innerHeight: window.innerHeight,
        devicePixelRatio: window.devicePixelRatio,
        canvasWidth: canvas?.width ?? 0,
        canvasHeight: canvas?.height ?? 0,
        cssWidth: rect?.width ?? 0,
        cssHeight: rect?.height ?? 0,
        left: rect?.left ?? 0,
        top: rect?.top ?? 0,
        right: rect?.right ?? 0,
        bottom: rect?.bottom ?? 0,
      };
    });

  try {
    const response = await page.goto(url, {
      waitUntil: "load",
      timeout: 60000,
    });
    if (!response || !response.ok()) {
      throw new Error(
        `Web export returned HTTP ${response?.status() ?? "no response"}`,
      );
    }

    await page.waitForSelector("canvas", { state: "visible", timeout: 60000 });
    await page.waitForTimeout(5000);

    const state = await page.evaluate(() => {
      const canvas = document.querySelector("canvas");
      const status = document.querySelector("#status");
      const rect = canvas?.getBoundingClientRect();
      return {
        readyState: document.readyState,
        title: document.title,
        engineType: typeof window.Engine,
        canvasWidth: canvas?.width ?? 0,
        canvasHeight: canvas?.height ?? 0,
        cssWidth: rect?.width ?? 0,
        cssHeight: rect?.height ?? 0,
        statusDisplay: status ? getComputedStyle(status).display : "missing",
        statusText: status?.textContent?.trim() ?? "",
      };
    });

    const assetChecks = await page.evaluate(async () => {
      const results = {};
      for (const asset of [
        "index.js",
        "index.wasm",
        "index.pck",
        "BUILD_INFO.json",
        "THIRD_PARTY_NOTICES.md",
        "licenses/GODOT_LICENSE.txt",
        "licenses/GODOT_VERSION.txt",
      ]) {
        const response = await fetch(asset, {
          method: "HEAD",
          cache: "no-store",
        });
        results[asset] = response.status;
      }
      return results;
    });

    // The page fills the screen and leaves it outside the game's settings, in
    // a browser that reports a page filling it as display-mode: fullscreen,
    // as a desktop one does (headless Chromium does not), and that turns a
    // page filling the screen as an Android phone's does (a computer's
    // refuses, as headless Chromium may).
    await page.evaluate(() => {
      const media = window.matchMedia.bind(window);
      window.matchMedia = (query) => (/display-mode:\s*fullscreen/.test(query) ? { matches: Boolean(document.fullscreenElement), media: query, onchange: null, addListener() {}, removeListener() {}, addEventListener() {}, removeEventListener() {}, dispatchEvent: () => false } : media(query));
      screen.orientation.lock = (turn) => {
        if (!document.fullscreenElement) return Promise.reject(new DOMException("not full screen", "SecurityError"));
        window.tiamatTurnAsked = turn;
        return Promise.resolve();
      };
    });
    const fullscreenFollowed = await followFullscreen(page, "computer", 10000);
    // Filling the screen, the game turned it the way the game is held, as it
    // asked the browser and as it says it did.
    const screenTurned = held && (await waitForEvent(page, "computer", "screen_turned", 1, 10000))
      ? events.get("computer").find((entry) => entry.event === "screen_turned").details
      : null;
    const turnAsked = await page.evaluate(() => window.tiamatTurnAsked ?? null);

    const viewportChecks = [];
    for (const profile of viewportProfiles) {
      await page.setViewportSize({
        width: profile.width,
        height: profile.height,
      });
      await page.waitForTimeout(500);
      const viewportState = await measure(page);
      viewportChecks.push({ profile, state: viewportState });
      await page.screenshot({
        path: path.join(artifactDir, `web-export-${profile.name}.png`),
        fullPage: true,
      });
    }

    // Played, the game keeps the screen from sleeping, as a phone would let
    // it with no touch for a while; its title lets it sleep.
    await page.setViewportSize({ width: viewportProfiles[0].width, height: viewportProfiles[0].height });
    const played = await playFromTitle(page, "computer");
    const screenKept = played && (await waitForEvent(page, "computer", "screen_kept_on", 1, 10000))
      ? events.get("computer").find((entry) => entry.event === "screen_kept_on").details
      : null;
    await page.screenshot({ path: path.join(artifactDir, "web-export-play.png") });
    // Played a while (an autosave waits two seconds after another), the page
    // hides, and the game's save reaches the browser's storage with no frame.
    await page.waitForTimeout(2500);
    const hidden = played ? await hidePage(page, "computer", 10000) : null;

    // The phone: the game, a tap at the middle of the screen, then the phone
    // turned upright.
    const phoneContext = await browser.newContext(phone);
    const phonePage = await phoneContext.newPage();
    watch(phonePage, "phone");
    const phoneResponse = await phonePage.goto(url, { waitUntil: "load", timeout: 60000 });
    if (!phoneResponse || !phoneResponse.ok()) {
      throw new Error(`Web export returned HTTP ${phoneResponse?.status() ?? "no response"} to a phone`);
    }
    await phonePage.waitForSelector("canvas", { state: "visible", timeout: 60000 });
    await phonePage.waitForTimeout(5000);
    await phonePage.touchscreen.tap(phone.viewport.width / 2, phone.viewport.height / 2);
    await phonePage.waitForTimeout(1000);
    const phoneChecks = [];
    for (const profile of phoneProfiles) {
      await phonePage.setViewportSize({ width: profile.width, height: profile.height });
      await phonePage.waitForTimeout(500);
      phoneChecks.push({ profile, state: await measure(phonePage) });
      await phonePage.screenshot({ path: path.join(artifactDir, `web-export-${profile.name}.png`) });
    }
    await phoneContext.close();

    // As the game's Web preset says, not as the export happens to hold: an
    // export that should install and lost its manifest fails.
    const installed = installsAsWebApp(game) ? await checkInstalled() : null;

    const failures = [];
    if (state.readyState !== "complete")
      failures.push(`document.readyState=${state.readyState}`);
    if (state.engineType !== "function")
      failures.push(`window.Engine type=${state.engineType}`);
    if (
      state.canvasWidth < 1 ||
      state.canvasHeight < 1 ||
      state.cssWidth < 1 ||
      state.cssHeight < 1
    ) {
      failures.push(`invalid canvas size ${JSON.stringify(state)}`);
    }
    if (state.statusDisplay !== "none" && state.statusDisplay !== "missing") {
      failures.push(`Godot status overlay still visible: ${state.statusText}`);
    }
    for (const check of viewportChecks) {
      const { profile, state: viewportState } = check;
      if (
        viewportState.innerWidth !== profile.width ||
        viewportState.innerHeight !== profile.height
      ) {
        failures.push(
          `${profile.name} viewport mismatch ${JSON.stringify(viewportState)}`,
        );
      }
      if (
        viewportState.canvasWidth < 1 ||
        viewportState.canvasHeight < 1 ||
        viewportState.cssWidth < 1 ||
        viewportState.cssHeight < 1
      ) {
        failures.push(
          `${profile.name} canvas has invalid size ${JSON.stringify(viewportState)}`,
        );
      }
      if (
        viewportState.left < -1 ||
        viewportState.top < -1 ||
        viewportState.right > profile.width + 1 ||
        viewportState.bottom > profile.height + 1
      ) {
        failures.push(
          `${profile.name} canvas escapes viewport ${JSON.stringify(viewportState)}`,
        );
      }
    }
    for (const { profile, state: phoneState } of phoneChecks) {
      if (
        Math.abs(phoneState.cssWidth - profile.width) > 1 ||
        Math.abs(phoneState.cssHeight - profile.height) > 1 ||
        Math.abs(phoneState.left) > 1 ||
        Math.abs(phoneState.top) > 1
      ) {
        failures.push(`${profile.name} canvas does not fill the screen ${JSON.stringify(phoneState)}`);
      }
      if (
        phoneState.canvasWidth < Math.floor(phoneState.cssWidth * phoneState.devicePixelRatio) - 2 ||
        phoneState.canvasHeight < Math.floor(phoneState.cssHeight * phoneState.devicePixelRatio) - 2
      ) {
        failures.push(`${profile.name} canvas draws at fewer pixels than the phone's ${JSON.stringify(phoneState)}`);
      }
    }
    for (const [name, view, touch] of [["computer", views.computer, false], ["phone", views.phone, true]]) {
      const startup = diagnostics.get(name);
      if (!startup) failures.push(`no startup diagnostic on the ${name}`);
      else if (startup.view !== view || startup.touch !== touch) {
        failures.push(`the ${name} shows the view ${startup.view} (touch ${startup.touch}), not ${view} (touch ${touch})`);
      }
    }
    if (!played) failures.push("the game does not start playing from its title with Enter");
    else if (screenKept !== "kept") failures.push(`the game played in a browser does not keep the screen on: ${screenKept ?? "it never asked"}`);
    const order = events.get("computer").map((entry) => entry.event);
    if (order.includes("screen_kept_on") && order.indexOf("screen_kept_on") < order.indexOf("play_started")) {
      failures.push("the game keeps the screen on before it is played");
    }
    if (played && (hidden.ran > 0 || hidden.held === 0)) {
      failures.push(`the game's page hid and the check did not hold its frames: ${hidden.ran} ran and ${hidden.held} waited`);
    } else if (played && hidden.saved !== "saved") {
      failures.push(`the game played a while does not save as its page hides: ${hidden.saved ?? "it never heard"}`);
    } else if (played && hidden.flushed !== "flushed") {
      failures.push(`the game's page hid and its files did not reach the browser's storage: ${hidden.flushed ?? "it never wrote them"}`);
    } else if (played && !hidden.stored) {
      failures.push("the game saved as its page hid, and the browser's storage holds no save written since");
    }
    if (held && !(String(turnAsked ?? "").startsWith(held) && screenTurned === turnAsked)) {
      failures.push(`the game filling the screen does not turn it ${held}: it asked ${turnAsked ?? "nothing"} and says ${screenTurned ?? "nothing"}`);
    }
    if (fullscreenFollowed.join() !== "on,off") {
      failures.push(`the game's Fullscreen follows the page filling the screen and leaving it as ${JSON.stringify(fullscreenFollowed)}, not ["on","off"]`);
    }
    if (consoleErrors.length)
      failures.push(`console errors: ${consoleErrors.join(" | ")}`);
    if (pageErrors.length)
      failures.push(`page errors: ${pageErrors.join(" | ")}`);
    for (const [asset, status] of Object.entries(assetChecks)) {
      if (status !== 200)
        failures.push(`${asset} HEAD returned HTTP ${status}`);
    }
    if (failedRequests.length)
      failures.push(`failed requests: ${failedRequests.join(" | ")}`);
    if (installed) failures.push(...installed.failures);

    console.log(
      JSON.stringify(
        {
          state,
          viewportChecks,
          phoneChecks,
          diagnostics: Object.fromEntries(diagnostics),
          assetChecks,
          fullscreenFollowed,
          screenTurned,
          turnAsked,
          play: { played, screenKept, hidden },
          consoleErrors,
          pageErrors,
          failedRequests,
          benignAbortedRequests,
          installed,
        },
        null,
        2,
      ),
    );

    if (failures.length) {
      throw new Error(failures.join("\n"));
    }

    console.log("WEB_BROWSER_SMOKE_OK");
  } finally {
    await browser.close();
    if (server) {
      await new Promise((resolve) => server.close(resolve));
    }
  }
}

main().catch((error) => {
  console.error(error && error.stack ? error.stack : String(error));
  process.exit(1);
});
