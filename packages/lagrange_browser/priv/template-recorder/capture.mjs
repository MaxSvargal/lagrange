// Captures one page of a site as a browser saw it
// (`capture-a-site-as-a-template` D3).
//
//   node capture.mjs <out> <url> --egress <spec> [--max-body <bytes>] [--state <file>]
//                    [--deadline <ms>]
//
// Chromium's only way out is `--egress`, the relay to the platform's egress
// proxy (`relay.mjs`, D2); the sandbox has no network of its own.
//
// The browser presents as an ordinary desktop Chrome: a
// Chrome user agent, a language, a timezone, a desktop viewport, and no
// automation flag on `navigator`. `--state` names a file of cookies and
// storage kept between the pages of one capture, read before the page loads
// and written after, so a bot check a site's first page passed is not asked
// again on its next page.
//
// `--deadline` is the time from launch after which the page is written with
// what it holds. The DOM, the stylesheets and the three widths are always
// taken; the canvases, the referenced assets, the clicks and the oversized
// hashes stop where the deadline finds them, and `cut_short` names each
// that did, so a heavy page arrives with less rather than not at all.
//
// Writes into <out>:
//
//   * `snapshot.json`: the URL, the settled DOM, the stylesheets as served,
//     every response (URL, type, status, content type, size, sha256 and the
//     body's file), the widgets clicked with the DOM before and after and the
//     responses that followed each click, the widgets left unclicked, the
//     requests that failed, and the screenshots' files. The DOM shows each
//     carousel on its first slide. The responses include every asset the
//     page's markup and stylesheets name, fetched when the page did not load
//     it (`referenced: true`). A page that cannot be captured writes
//     `{"url", "failure"}` only, and the platform fails that page alone.
//   * `screenshots/<width>.png`: full page, at 390, 768 and 1440 px.
//   * `styles/<width>.json`: at each of those widths, the elements'
//     geometry and computed styles (`structure.mjs`'s `collectFacts`), at
//     most `MAX_ELEMENTS`, read at the moment the
//     screenshot shows. A width whose facts cannot be read has none; the
//     capture goes on.
//   * In `snapshot.json`, `canvases`: each `<canvas>` of
//     at least 64 x 64 px at 1440 px, in document order, at most
//     `CANVAS_MAX`: `{n, kind, box, images, code: [{url, line, column,
//     role}], moving, blank, colors, frames}`. An init script (`canvasProbe`)
//     records, per canvas and without touching the DOM, its context's kind,
//     the URLs of the images it draws (`drawImage`, WebGL's `texImage2D`
//     and `texSubImage2D`, through `createImageBitmap` and a fetched blob)
//     and the script positions that create and draw it, from the call's
//     stack. `frames` is `canvases/<n>.png`: `CANVAS_FRAMES` clips of the
//     canvas, `CANVAS_FRAME_MS` of the page's time apart under the paused
//     clock, side by side (`canvas.mjs`); `moving`, `blank` and `colors`
//     are read from them. A canvas that cannot be clipped is left out, and
//     a failure records none; the capture goes on.
//   * A canvas the page hands to a dedicated worker
//     (`transferControlToOffscreen`) is recorded from inside the worker
//     (`capture-copies-canvas-islands` D1, D2): the worker's script is
//     fulfilled with `workerProbe` prepended, and the stored body is the
//     script without it. Its entry adds `island` (`island.mjs`): the
//     worker, the transfer's position, what the worker loaded, the messages
//     posted to it and on the channels handed to it before the first frame,
//     and the kinds posted after.
//   * In `snapshot.json`, `coverage`: `{<width>: share}` for a width whose
//     screenshot shows less than the page's content (under 0.95), when an
//     element scrolls its overflow in a way neither the transform unrolling
//     nor the screen pager undoes.
//
// Each width is shot by `shoot.mjs`'s `shootWidth`, as `compare.mjs`
// shoots the adaptation: the page's clock is installed before it loads and
// paused while the width is measured and shot.
//   * `responses/<sha256>`: each response body up to `--max-body` bytes.
//
// ⚠️ It follows no links. A navigation of the page after it loaded is
// aborted before it leaves the browser, and what caused it is recorded as a
// link, so the source site is asked for the given URL and what that page
// loads, nothing else.
import { chromium } from "playwright";
import { createHash } from "node:crypto";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { proxyServer } from "./relay.mjs";
import {
  HEIGHT,
  contextOptions,
  installClock,
  launch,
  pause,
  resetCarousels,
  shootWidth,
  stopAutoplay,
} from "./shoot.mjs";
import { PNG } from "pngjs";
import { colors, isBlank, moving, strip } from "./canvas.mjs";
import { encode, islandOf } from "./island.mjs";
import { dependence, offsets as filmOffsets, takeFilms } from "./film.mjs";
import pixelmatch from "pixelmatch";

const WIDTHS = [1440, 768, 390];
const LOAD_MS = 60_000;
const IDLE_MS = 500;
const IDLE_MAX_MS = 8_000;
const SCROLL_STEPS = 60;
const CLICKS = 30;
const CLICK_BUDGET_MS = 60_000;
const CANVAS_MIN = 64;
const CANVAS_MAX = 8;
const CANVAS_FRAMES = 6;
const CANVAS_FRAME_MS = 400;
const CANVAS_SETTLE_MS = 500;
const WORKER_CHECK_MS = 500;
const DEADLINE_MS = 390_000;
// The scroll that wakes lazy content stops after this long, and each of its
// steps waits at most `SCROLL_IDLE_MAX_MS` for the network: a page that never
// goes quiet (analytics, polling) must not use the budget the DOM and the
// three widths need.
const SCROLL_BUDGET_MS = 60_000;
const SCROLL_IDLE_MAX_MS = 2_000;
// A body that never ends (a streamed video, a long poll) counts as settled
// after this long, so it cannot hold the steps after it to the deadline.
const BODY_WAIT_MS = 30_000;
// After the deadline `main` writes the page as failed rather than let the
// platform's timeout kill the run with nothing written.
const WATCHDOG_GRACE_MS = 20_000;

// A bot check answers the first request with one of these and a script that
// earns a cookie and reloads; the browser waits this long for it.
const CHALLENGE_STATUSES = [401, 403, 429, 503];
const CHALLENGE_MS = 20_000;

const SIGN_IN_PATH = /sign.?in|log.?in|auth|account\/login|session/i;

const WIDGETS = [
  "[aria-expanded]",
  "[aria-haspopup]",
  "[aria-controls]",
  '[role="tab"]',
  '[role="menu"]',
  '[role="menubar"]',
  '[role="dialog"]',
  '[role="listbox"]',
  '[role="combobox"]',
  "details > summary",
  '[aria-roledescription="carousel"] button',
  "[data-slide]",
  "[data-bs-slide]",
].join(",");
// A control with no ARIA a script may still drive (a theme or language
// switch, a slider's arrows), tried after the widgets above; a form's own
// buttons are left alone.
const CONTROLS = ['button:not([type="submit"])', '[role="button"]', "[onclick]"].join(",");

const CAPTCHA =
  'iframe[src*="recaptcha"], iframe[src*="hcaptcha"], iframe[src*="challenges.cloudflare.com"], ' +
  '.g-recaptcha, .h-captcha, .cf-turnstile, #challenge-form, #cf-challenge-running';

function parseArgs(argv) {
  const [out, url, ...rest] = argv;
  const options = { out, url, egress: null, maxBody: 25_000_000, state: null, deadline: DEADLINE_MS };
  for (let i = 0; i < rest.length; i += 2) {
    if (rest[i] === "--egress") options.egress = rest[i + 1];
    if (rest[i] === "--max-body") options.maxBody = Number(rest[i + 1]);
    if (rest[i] === "--state") options.state = rest[i + 1];
    if (rest[i] === "--deadline") options.deadline = Number(rest[i + 1]);
  }
  if (!out || !url || !options.egress) {
    process.stderr.write("usage: capture.mjs <out> <url> --egress <spec> [--max-body <bytes>]\n");
    process.exit(2);
  }
  return options;
}

const sha256 = (bytes) => createHash("sha256").update(bytes).digest("hex");

// The path of a URL without its fragment, which is how two addresses of one
// document compare.
const documentOf = (url) => {
  try {
    const u = new URL(url);
    u.hash = "";
    return u.toString();
  } catch {
    return url;
  }
};

async function main() {
  const started = Date.now();
  const { out, url, egress, maxBody, state, deadline } = parseArgs(process.argv.slice(2));
  await mkdir(join(out, "screenshots"), { recursive: true });
  await mkdir(join(out, "responses"), { recursive: true });
  await mkdir(join(out, "styles"), { recursive: true });

  const browser = await launch(await proxyServer(egress));

  const watchdog = setTimeout(async () => {
    const failure = `the page did not finish capturing within ${Math.round((deadline + WATCHDOG_GRACE_MS) / 1000)} s`;
    await writeFile(join(out, "snapshot.json"), JSON.stringify({ url, failure })).catch(() => null);
    process.stdout.write(`failed ${failure}\n`);
    process.exit(0);
  }, deadline + WATCHDOG_GRACE_MS);

  try {
    const snapshot = await capture(browser, { out, url, maxBody, state, deadline: started + deadline });
    await writeFile(join(out, "snapshot.json"), JSON.stringify(snapshot));
    process.stdout.write(snapshot.failure ? `failed ${snapshot.failure}\n` : "captured\n");
  } finally {
    clearTimeout(watchdog);
    await browser.close();
  }
}

async function stored(state) {
  if (!state) return undefined;
  try {
    return JSON.parse(await readFile(state, "utf8"));
  } catch {
    return undefined;
  }
}

async function capture(browser, { out, url, maxBody, state, deadline }) {
  const context = await browser.newContext({
    ...contextOptions(browser, WIDTHS[0]),
    storageState: await stored(state),
  });

  try {
    return await capturePage(context, { out, url, maxBody, deadline });
  } finally {
    if (state) await context.storageState({ path: state }).catch(() => null);
  }
}

async function capturePage(context, { out, url, maxBody, deadline }) {
  const left = () => deadline - Date.now();
  const cutShort = [];
  // The service-worker scripts the page asked to register: contexts block
  // workers, so the call is only noted.
  await context.addInitScript(() => {
    const workers = navigator.serviceWorker;
    if (!workers || typeof workers.register !== "function") return;
    const register = workers.register.bind(workers);
    workers.register = (url, ...rest) => {
      try {
        (window.__lagrangeWorkers ||= []).push(new URL(String(url), document.baseURI).href);
      } catch {}
      return register(url, ...rest);
    };
  });
  const page = await context.newPage();
  // Runs with real time until a width is shot (`shoot.mjs`).
  await installClock(page);
  await page.addInitScript({ content: `(${canvasProbe})(${encode});` });

  // Requests in flight, for "the network is idle" at any point, not only at load.
  let inflight = 0;
  let lastChange = Date.now();
  const began = () => {
    inflight++;
    lastChange = Date.now();
  };
  const ended = () => {
    inflight = Math.max(0, inflight - 1);
    lastChange = Date.now();
  };
  page.on("request", began);
  page.on("requestfinished", ended);
  page.on("requestfailed", ended);

  // What the page asked for and did not get, for the review.
  const failed = [];
  page.on("requestfailed", (request) =>
    failed.push({ url: request.url(), error: request.failure()?.errorText ?? null }),
  );

  // `settle` counts the moment as network activity, for an action whose
  // requests start a frame later (an IntersectionObserver after a scroll):
  // without it, a quiet network reads as idle before they are asked for.
  const idle = async ({ settle = false, max = IDLE_MAX_MS } = {}) => {
    if (settle) lastChange = Date.now();
    const start = Date.now();
    const limit = Math.min(max, Math.max(0, left()));
    while (Date.now() - start < limit) {
      if (inflight === 0 && Date.now() - lastChange >= IDLE_MS) return;
      await page.waitForTimeout(100);
    }
  };

  // Which script asked for which: the CDP initiator of each
  // script request, read by the script analyst to keep a unit with its loader.
  const initiators = {};
  try {
    const cdp = await context.newCDPSession(page);
    await cdp.send("Network.enable");
    cdp.on("Network.requestWillBeSent", (event) => {
      if (event.type !== "Script") return;
      const from = event.initiator?.url || event.initiator?.stack?.callFrames?.[0]?.url;
      if (from && from !== event.request.url) initiators[event.request.url] = from;
    });
  } catch (error) {
    process.stderr.write(`initiators: ${firstLine(error.message)}\n`);
  }

  // Every response, in arrival order; a click takes the ones after its mark.
  const responses = [];
  const pending = [];
  page.on("response", (response) =>
    pending.push(
      Promise.race([
        record(response, responses, out, maxBody),
        new Promise((resolve) => setTimeout(resolve, BODY_WAIT_MS).unref()),
      ]),
    ),
  );
  const isWorkerScript = (url) =>
    Promise.race([
      page.evaluate((u) => window.__lagrangeWorkerUrls?.(u) ?? false, url).catch(() => false),
      new Promise((resolve) => setTimeout(() => resolve(false), WORKER_CHECK_MS)),
    ]);

  // The main frame's documents, for a bot check's reload.
  const documents = [];
  page.on("response", (response) => {
    const request = response.request();
    if (request.isNavigationRequest() && request.frame() === page.mainFrame()) documents.push(response);
  });

  // Once loaded, the page is not left: a navigation is aborted and noted.
  let loaded = false;
  const navigations = [];
  await page.route("**/*", async (route) => {
    const request = route.request();
    if (loaded && request.isNavigationRequest() && request.frame() === page.mainFrame()) {
      navigations.push(request.url());
      return route.abort("aborted");
    }
    if (request.resourceType() === "script" && (await isWorkerScript(request.url()))) {
      return probeWorker(route);
    }
    return route.continue();
  });

  let main;
  try {
    main = await page.goto(url, { waitUntil: "load", timeout: LOAD_MS });
  } catch (error) {
    const timedOut = error.name === "TimeoutError";
    return {
      url,
      failure: timedOut
        ? `the page did not load within ${LOAD_MS / 1000} s`
        : `the page did not load: ${firstLine(error.message)}`,
    };
  }
  if (!CHALLENGE_STATUSES.includes(main?.status())) await stopAutoplay(page);
  await idle();

  const judged = await judge(page, url, main, { documents, idle });
  if (judged.failure) return { url, failure: judged.failure };
  main = judged.main;
  loaded = true;

  if (!(await scrollToEnd(page, idle, left))) cutShort.push("scroll");
  await resetCarousels(page);
  if (!(await settled(pending, left()))) cutShort.push("responses");

  const dom = await page.content();
  const served = servedDocument(responses, main);
  const globals = await page.evaluate(libraryGlobals, LIBRARY_GLOBALS).catch(() => []);
  const serviceWorkers = await page.evaluate(() => window.__lagrangeWorkers || []).catch(() => []);
  const stylesheets = await stylesheetsOf(page, responses, out);

  const screenshots = {};
  const styles = {};
  const coverage = {};
  for (const width of WIDTHS) {
    await page.setViewportSize({ width, height: HEIGHT });
    await idle();
    const file = `screenshots/${width}.png`;
    const shot = await shootWidth(page, width, { log: (line) => process.stderr.write(`${line}\n`) });
    await writeFile(join(out, file), shot.png);
    if (shot.coverage !== null) coverage[width] = shot.coverage;
    if (shot.facts) {
      await writeFile(join(out, `styles/${width}.json`), JSON.stringify(shot.facts));
      styles[width] = `styles/${width}.json`;
    }
    screenshots[width] = file;
  }
  await page.setViewportSize({ width: WIDTHS[0], height: HEIGHT });
  await page.evaluate(() => window.scrollTo(0, 0));
  await idle();
  const canvases = await recordCanvases(page, out, left);
  if (canvases.cut) cutShort.push("canvases");
  await page.evaluate(() => window.scrollTo(0, 0));

  if (!(await fetchReferenced(page, { responses, out, maxBody, left }))) cutShort.push("referenced");

  const film = await recordFilm(page, context, { out, left, cutShort });
  await page.setViewportSize({ width: WIDTHS[0], height: HEIGHT });

  const { widgets, unclicked } = await clickWidgets(page, { idle, responses, pending, navigations, left });
  if (unclicked.some(({ reason }) => reason === "deadline")) cutShort.push("clicks");
  await page.setViewportSize({ width: WIDTHS[0], height: HEIGHT });
  if (!(await settled(pending, left())) && !cutShort.includes("responses")) cutShort.push("responses");
  if (!(await hashOversized(page, responses, maxBody, left))) cutShort.push("oversized");

  return {
    url,
    final_url: page.url(),
    status: main ? main.status() : null,
    title: await page.title(),
    dom,
    served,
    initiators,
    globals,
    serviceWorkers: [...new Set(serviceWorkers)],
    stylesheets,
    responses: responses.map(({ index, ...entry }) => entry),
    widgets,
    unclicked,
    failed,
    screenshots,
    styles,
    coverage,
    canvases: canvases.recorded,
    ...(film ? { film } : {}),
    cut_short: cutShort,
  };
}

// The scroll film: the page shot at each offset with its
// scripts running (the page's clock advanced after each scroll), then in a
// context with JavaScript off. Each shot is a viewport-sized JPEG; the
// distance of a shot from its twin is a pixelmatch share.
const FILM_SCROLL_MS = 250;
const FILM_BARE_SETTLE_MS = 150;
const FILM_QUALITY = 80;
const FILM_PIXEL_THRESHOLD = 0.1;

function pixelDistance(a, b) {
  if (a.width !== b.width || a.height !== b.height) return 1;
  const differing = pixelmatch(a.data, b.data, null, a.width, a.height, { threshold: FILM_PIXEL_THRESHOLD });
  return Math.min(1, differing / (a.width * a.height));
}

async function recordFilm(page, context, { out, left, cutShort }) {
  let bare = null;
  const sheets = { run: [], bare: [] };
  const twins = new Map();
  try {
    await page.setViewportSize({ width: WIDTHS[0], height: HEIGHT });
    const height = await page.evaluate(() => document.documentElement.scrollHeight);
    const list = filmOffsets(height, HEIGHT);
    await mkdir(join(out, "film/run"), { recursive: true });
    await mkdir(join(out, "film/bare"), { recursive: true });
    const paused = await pause(page);

    const scrollTo = (target, y) => target.evaluate((top) => window.scrollTo({ top, behavior: "instant" }), y);
    const take = async (kind, target, offset) => {
      const file = `film/${kind}/${offset}.jpg`;
      await writeFile(join(out, file), await target.screenshot({ type: "jpeg", quality: FILM_QUALITY }));
      return { file, png: PNG.sync.read(await target.screenshot({ type: "png" })) };
    };

    const result = await takeFilms({
      offsets: list,
      now: Date.now,
      deadline: Date.now() + Math.max(0, left()),
      shoot: async (kind, offset) => {
        if (kind === "run") {
          await scrollTo(page, offset);
          if (paused) await page.clock.runFor(FILM_SCROLL_MS).catch(() => null);
          else await page.waitForTimeout(FILM_SCROLL_MS);
          const shot = await take("run", page, offset);
          twins.set(offset, shot.png);
          sheets.run.push(shot.png);
          return { offset, file: shot.file, distance: 0 };
        }
        if (!bare) bare = await openBare(page, context);
        await scrollTo(bare, offset);
        await bare.waitForTimeout(FILM_BARE_SETTLE_MS);
        const shot = await take("bare", bare, offset);
        sheets.bare.push(shot.png);
        return { offset, file: shot.file, distance: pixelDistance(twins.get(offset), shot.png) };
      },
    });
    if (paused) await page.clock.resume().catch(() => null);
    await page.evaluate(() => window.scrollTo(0, 0));
    cutShort.push(...result.cut_short);

    if (result.run.length === 0 || result.bare.length === 0) return null;
    const paired = result.run.slice(0, result.bare.length);
    const run = paired.map((shot, i) => ({ ...shot, distance: result.bare[i].distance }));
    const sheet = async (kind, frames) => {
      const laid = strip(frames.slice(0, paired.length));
      const png = new PNG({ width: laid.width, height: laid.height });
      png.data = Buffer.from(laid.data.buffer, laid.data.byteOffset, laid.data.byteLength);
      await writeFile(join(out, `film/${kind}.png`), PNG.sync.write(png));
      return `film/${kind}.png`;
    };

    return {
      viewport: [WIDTHS[0], HEIGHT],
      offsets: paired.map((shot) => shot.offset),
      run: run.map((shot) => shot.file),
      bare: result.bare.map((shot) => shot.file),
      sheets: { run: await sheet("run", sheets.run), bare: await sheet("bare", sheets.bare) },
      ...dependence(run, result.bare),
    };
  } catch (error) {
    process.stderr.write(`film: ${firstLine(error.message)}\n`);
    cutShort.push("film");
    return null;
  } finally {
    await bare?.context().close().catch(() => null);
  }
}

// The page with JavaScript off, in its own context with the same cookies.
async function openBare(page, context) {
  const browser = context.browser();
  const state = await context.storageState();
  const fresh = await browser.newContext({
    ...contextOptions(browser, WIDTHS[0]),
    javaScriptEnabled: false,
    storageState: state,
  });
  const bare = await fresh.newPage();
  await bare.goto(page.url(), { waitUntil: "load", timeout: LOAD_MS });
  await bare.waitForTimeout(FILM_BARE_SETTLE_MS);
  return bare;
}

// Globals that name an animation or scroll library, for the script analyst.
const LIBRARY_GLOBALS = [
  "gsap", "ScrollTrigger", "ScrollSmoother", "THREE", "Lenis", "LocomotiveScroll", "lottie", "Swiper",
  "jQuery", "PIXI", "Matter", "anime", "barba", "ScrollMagic", "AOS", "Webflow", "Splide", "Flickity",
  "videojs", "Plyr", "Rellax", "Alpine", "Vue", "React", "__NEXT_DATA__", "__NUXT__", "Shopify",
];

function libraryGlobals(names) {
  return names.filter((name) => typeof window[name] !== "undefined");
}

// The main document as the server sent it: the stored body of
// the last navigation response for the final URL, or null when it was not kept.
function servedDocument(responses, main) {
  if (!main) return null;
  const url = main.url();
  for (let i = responses.length - 1; i >= 0; i--) {
    const entry = responses[i];
    if (entry.type === "document" && entry.url === url && entry.body) return entry.body;
  }
  return null;
}

// Whether every response was written before `ms` ran out; one still being
// read is left as far as it got.
async function settled(pending, ms) {
  let timer;
  const out = new Promise((resolve) => (timer = setTimeout(() => resolve(false), Math.max(0, ms))));
  try {
    return await Promise.race([Promise.all(pending).then(() => true), out]);
  } finally {
    clearTimeout(timer);
  }
}

// Runs in the page before its own scripts (`addInitScript`): what each
// canvas is, draws and is drawn by, kept in a WeakMap so the DOM is not
// touched, read with the non-enumerable `window.__lagrangeCanvases()`. A
// canvas handed to a worker keeps that worker's URL and options, the
// messages posted to it and the traffic on the channels handed to it, each
// written down when posted (`encode`, given as source).
function canvasProbe(encode) {
  const MAX_IMAGES = 20;
  const MAX_SITES = 6;
  const MAX_STACKS = 200;
  const MAX_POSTS = 200;
  const records = new WeakMap();
  const sources = new WeakMap();

  const recordOf = (canvas) => {
    if (typeof HTMLCanvasElement === "undefined" || !(canvas instanceof HTMLCanvasElement)) return null;
    let record = records.get(canvas);
    if (!record) {
      record = { kind: null, images: [], code: [], sites: new Set(), stacks: 0 };
      records.set(canvas, record);
    }
    return record;
  };

  // The first page script on the stack, and the first of another script
  // below it (a library's caller), once per call site.
  const site = (record, role) => {
    if (record.code.length >= MAX_SITES || record.stacks++ >= MAX_STACKS) return;
    const frames = [];
    for (const line of String(new Error().stack || "").split("\n").slice(1)) {
      const found = /(https?:\/\/[^\s()]+?):(\d+):(\d+)\)?\s*$/.exec(line);
      if (!found) continue;
      if (frames.length && frames.some((f) => f.url === found[1])) continue;
      frames.push({ url: found[1], line: Number(found[2]), column: Number(found[3]), role });
      if (frames.length === 2) break;
    }
    for (const frame of frames) {
      const key = `${frame.url}:${frame.line}:${frame.column}`;
      if (record.sites.has(key) || record.code.length >= MAX_SITES) continue;
      record.sites.add(key);
      record.code.push(frame);
    }
  };

  const urlOf = (source) => {
    try {
      if (!source || typeof source !== "object") return null;
      if (typeof HTMLImageElement !== "undefined" && source instanceof HTMLImageElement)
        return source.currentSrc || source.src || null;
      if (typeof HTMLVideoElement !== "undefined" && source instanceof HTMLVideoElement)
        return source.currentSrc || source.src || null;
      if (typeof SVGImageElement !== "undefined" && source instanceof SVGImageElement)
        return source.href?.baseVal || null;
      return sources.get(source) || null;
    } catch {
      return null;
    }
  };

  const image = (record, source) => {
    const url = urlOf(source);
    if (!url || !/^https?:/.test(url)) return;
    if (record.images.length < MAX_IMAGES && !record.images.includes(url)) record.images.push(url);
  };

  const wrap = (proto, name, before) => {
    const original = proto?.[name];
    if (typeof original !== "function") return;
    proto[name] = function (...args) {
      try {
        before.call(this, args);
      } catch {
        // The probe never breaks the page.
      }
      return original.apply(this, args);
    };
  };

  wrap(HTMLCanvasElement.prototype, "getContext", function ([kind]) {
    const record = recordOf(this);
    if (record && !record.kind) {
      record.kind = String(kind);
      site(record, "create");
    }
  });

  wrap(globalThis.CanvasRenderingContext2D?.prototype, "drawImage", function ([source]) {
    const record = recordOf(this.canvas);
    if (record) {
      image(record, source);
      site(record, "draw");
    }
  });

  for (const Gl of [globalThis.WebGLRenderingContext, globalThis.WebGL2RenderingContext]) {
    for (const name of ["texImage2D", "texSubImage2D"]) {
      wrap(Gl?.prototype, name, function (args) {
        const record = recordOf(this.canvas);
        if (record) {
          image(record, args[args.length - 1]);
          site(record, "draw");
        }
      });
    }
    for (const name of ["drawArrays", "drawElements"]) {
      wrap(Gl?.prototype, name, function () {
        const record = recordOf(this.canvas);
        if (record) site(record, "draw");
      });
    }
  }

  // An image drawn from a bitmap or a fetched blob, traced to its URL.
  const createImageBitmap = globalThis.createImageBitmap;
  if (typeof createImageBitmap === "function") {
    globalThis.createImageBitmap = function (source, ...rest) {
      const url = urlOf(source);
      return createImageBitmap.call(this, source, ...rest).then((bitmap) => {
        if (url) sources.set(bitmap, url);
        return bitmap;
      });
    };
  }
  const blob = globalThis.Response?.prototype.blob;
  if (typeof blob === "function") {
    Response.prototype.blob = function () {
      const url = this.url;
      return blob.call(this).then((body) => {
        if (url) sources.set(body, url);
        return body;
      });
    };
  }

  // Islands: an OffscreenCanvas maps to its element, a Worker to what was
  // posted to it, a port to its channel's other end.
  const offscreens = new WeakMap();
  const workers = new WeakMap();
  const workerUrls = new Set();
  const partners = new WeakMap();
  const watched = new WeakMap();
  const islands = [];

  const transfer = globalThis.HTMLCanvasElement?.prototype.transferControlToOffscreen;
  if (typeof transfer === "function") {
    HTMLCanvasElement.prototype.transferControlToOffscreen = function (...args) {
      const offscreen = transfer.apply(this, args);
      try {
        const record = recordOf(this);
        if (record) {
          offscreens.set(offscreen, this);
          record.offscreen = offscreen;
          site(record, "transfer");
        }
      } catch {
        // The probe never breaks the page.
      }
      return offscreen;
    };
  }

  const Channel = globalThis.MessageChannel;
  if (typeof Channel === "function") {
    const Wrapped = function MessageChannel() {
      const channel = Reflect.construct(Channel, [], new.target || Wrapped);
      partners.set(channel.port1, channel.port2);
      partners.set(channel.port2, channel.port1);
      return channel;
    };
    Wrapped.prototype = Channel.prototype;
    globalThis.MessageChannel = Wrapped;
  }

  const contextOf = (island) => ({
    canvasOf: (v) => {
      const i = island.canvases.indexOf(v);
      return i < 0 ? null : i;
    },
    portOf: (v) => {
      const i = island.ports.findIndex((p) => p.port === v);
      return i < 0 ? null : i;
    },
    imageUrl: (v) => urlOf(v),
    isImage: (v) =>
      [globalThis.ImageBitmap, globalThis.Blob, globalThis.HTMLImageElement, globalThis.ImageData].some(
        (Type) => typeof Type === "function" && v instanceof Type,
      ),
  });

  const note = (island, list, entry, value) => {
    if (list.length < MAX_POSTS) list.push({ ...entry, at: performance.now(), value: encode(value, contextOf(island)) });
  };

  const handed = (island, list) => {
    for (const item of list) {
      const element = offscreens.get(item);
      if (element && !island.canvases.includes(item)) {
        island.canvases.push(item);
        const record = recordOf(element);
        if (record && !record.island) record.island = island;
      }
      if (typeof MessagePort === "function" && item instanceof MessagePort && !island.ports.some((p) => p.port === item)) {
        const entry = { port: item, traffic: [] };
        island.ports.push(entry);
        const partner = partners.get(item);
        if (partner) {
          watched.set(partner, { island, entry });
          partner.addEventListener("message", (event) => note(island, entry.traffic, { dir: "in" }, event.data));
        }
      }
    }
  };

  const NativeWorker = globalThis.Worker;
  if (typeof NativeWorker === "function") {
    const Wrapped = function Worker(url, options) {
      let island = null;
      try {
        const href = new URL(String(url), location.href).href;
        workerUrls.add(href.split("#")[0]);
        const kept = {};
        for (const key of ["type", "name", "credentials"]) if (typeof options?.[key] === "string") kept[key] = options[key];
        island = { url: href, options: kept, canvases: [], ports: [], posts: [] };
        islands.push(island);
      } catch {
        // The probe never breaks the page.
      }
      const worker = Reflect.construct(NativeWorker, [url, options], new.target || Wrapped);
      if (island) workers.set(worker, island);
      return worker;
    };
    Wrapped.prototype = NativeWorker.prototype;
    globalThis.Worker = Wrapped;

    const post = NativeWorker.prototype.postMessage;
    NativeWorker.prototype.postMessage = function (message, options) {
      try {
        const island = workers.get(this);
        if (island) {
          const list = Array.isArray(options) ? options : Array.isArray(options?.transfer) ? options.transfer : [];
          handed(island, list);
          note(island, island.posts, {}, message);
        }
      } catch {
        // The probe never breaks the page.
      }
      return post.apply(this, arguments);
    };
  }

  const portPost = globalThis.MessagePort?.prototype.postMessage;
  if (typeof portPost === "function") {
    MessagePort.prototype.postMessage = function (message) {
      try {
        const seen = watched.get(this);
        if (seen) note(seen.island, seen.entry.traffic, { dir: "out" }, message);
      } catch {
        // The probe never breaks the page.
      }
      return portPost.apply(this, arguments);
    };
  }

  Object.defineProperty(window, "__lagrangeWorkerUrls", {
    enumerable: false,
    value: (url) => workerUrls.has(String(url).split("#")[0]),
  });

  const islandOf = (record) => {
    const island = record?.island;
    if (!island) return null;
    return {
      worker: { url: island.url, options: island.options },
      canvas: Math.max(0, island.canvases.indexOf(record.offscreen)),
      transfer: record.code.find(({ role }) => role === "transfer") ?? null,
      posts: island.posts,
      ports: island.ports.map(({ port, traffic }) => ({ traffic, peer: peerOf(island, port) })),
    };
  };

  const peerOf = (island, port) => {
    const partner = partners.get(port);
    for (const other of islands) {
      const at = other === island ? -1 : other.ports.findIndex((p) => p.port === partner);
      if (at >= 0) return { worker: { url: other.url, options: other.options }, posts: other.posts, port: at };
    }
    return null;
  };

  Object.defineProperty(window, "__lagrangeCanvases", {
    enumerable: false,
    value: () =>
      [...document.querySelectorAll("canvas")].map((canvas, index) => {
        const record = records.get(canvas);
        const box = canvas.getBoundingClientRect();
        return {
          index,
          kind: record?.kind ?? null,
          images: record?.images ?? [],
          code: record?.code ?? [],
          island: islandOf(record),
          box: [
            Math.round(box.left + window.scrollX),
            Math.round(box.top + window.scrollY),
            Math.round(box.width),
            Math.round(box.height),
          ],
        };
      }),
  });
}

// Runs in a worker ahead of its own script (prepended by `probeWorker`):
// what each OffscreenCanvas is and is drawn by, and every URL the worker
// loads, in order, read with the non-enumerable `self.__lagrangeWorker()`.
// `shift` is the number of lines the prefix adds, so a position in the
// worker's own script is its line in the stored body.
function workerProbe(shift) {
  if (self.__lagrangeWorker) return;
  const MAX_SITES = 6;
  const MAX_STACKS = 200;
  const MAX_LOADED = 200;
  const records = new WeakMap();
  const canvases = [];
  const loaded = [];
  const fetched = [];
  const own = self.location.href;
  let received = 0;
  self.addEventListener("message", () => received++);

  const recordOf = (canvas) => {
    if (typeof OffscreenCanvas === "undefined" || !(canvas instanceof OffscreenCanvas)) return null;
    let record = records.get(canvas);
    if (!record) {
      record = { kind: null, code: [], sites: new Set(), stacks: 0, drewAfter: null };
      records.set(canvas, record);
      canvases.push(record);
    }
    return record;
  };

  const site = (record, role) => {
    if (record.code.length >= MAX_SITES || record.stacks++ >= MAX_STACKS) return;
    for (const line of String(new Error().stack || "").split("\n").slice(1)) {
      const found = /(https?:\/\/[^\s()]+?):(\d+):(\d+)\)?\s*$/.exec(line);
      if (!found) continue;
      const url = found[1];
      let at = Number(found[2]);
      if (url === own) {
        if (at <= shift) continue;
        at -= shift;
      }
      const key = `${url}:${at}:${found[3]}`;
      if (!record.sites.has(key)) {
        record.sites.add(key);
        record.code.push({ url, line: at, column: Number(found[3]), role });
      }
      return;
    }
  };

  const wrap = (proto, name, before) => {
    const original = proto?.[name];
    if (typeof original !== "function") return;
    proto[name] = function (...args) {
      try {
        before.call(this, args);
      } catch {
        // The probe never breaks the worker.
      }
      return original.apply(this, args);
    };
  };

  wrap(globalThis.OffscreenCanvas?.prototype, "getContext", function ([kind]) {
    const record = recordOf(this);
    if (record && !record.kind) {
      record.kind = String(kind);
      site(record, "create");
    }
  });
  const drew = (record) => {
    if (record.drewAfter == null) record.drewAfter = received;
  };
  const Context2D = globalThis.OffscreenCanvasRenderingContext2D?.prototype;
  wrap(Context2D, "drawImage", function () {
    const record = recordOf(this.canvas);
    if (record) site(record, "draw");
  });
  for (const name of ["drawImage", "fill", "fillRect", "fillText", "stroke", "strokeRect", "strokeText", "putImageData"]) {
    wrap(Context2D, name, function () {
      const record = recordOf(this.canvas);
      if (record) drew(record);
    });
  }
  for (const Gl of [globalThis.WebGLRenderingContext, globalThis.WebGL2RenderingContext]) {
    for (const name of ["texImage2D", "texSubImage2D", "drawArrays", "drawElements"]) {
      wrap(Gl?.prototype, name, function () {
        const record = recordOf(this.canvas);
        if (record) site(record, "draw");
      });
    }
    for (const name of ["drawArrays", "drawElements", "drawArraysInstanced", "drawElementsInstanced", "drawRangeElements"]) {
      wrap(Gl?.prototype, name, function () {
        const record = recordOf(this.canvas);
        if (record) drew(record);
      });
    }
  }

  const load = (url, into = []) => {
    try {
      const href = new URL(String(url), own).href;
      if (loaded.length < MAX_LOADED) loaded.push(href);
      if (into.length < MAX_LOADED) into.push(href);
    } catch {
      // A URL the worker could not load either.
    }
  };
  wrap(self, "importScripts", (urls) => urls.forEach((url) => load(url)));
  wrap(self, "fetch", ([input]) => load(typeof input === "object" && input?.url ? input.url : input, fetched));

  Object.defineProperty(self, "__lagrangeWorker", {
    enumerable: false,
    value: () => ({
      url: own,
      canvases: canvases.map(({ kind, code, drewAfter }) => ({ kind, code, drewAfter })),
      loaded,
      fetched,
    }),
  });
}

const WORKER_PREFIX = (() => {
  const head = `(${workerProbe})(`;
  return Buffer.from(`${head}${head.split("\n").length});\n`);
})();

// Each canvas the probe saw at 1440 px, its frames clipped under the paused
// clock and laid in a strip. A failure records none.
async function recordCanvases(page, out, left) {
  try {
    const found = await page.evaluate(() => window.__lagrangeCanvases?.() ?? []);
    const wanted = found
      .filter(({ box }) => box[2] >= CANVAS_MIN && box[3] >= CANVAS_MIN)
      .slice(0, CANVAS_MAX);
    if (wanted.length === 0) return { recorded: [], cut: false };
    await mkdir(join(out, "canvases"), { recursive: true });

    const canvases = [];
    for (const [n, canvas] of wanted.entries()) {
      if (left() <= 0) return { recorded: canvases, cut: true };
      try {
        canvases.push(await recordCanvas(page, out, n, canvas));
      } catch (error) {
        process.stderr.write(`canvas ${n}: ${firstLine(error.message)}\n`);
      }
    }
    return { recorded: canvases, cut: false };
  } catch (error) {
    process.stderr.write(`canvases: ${firstLine(error.message)}\n`);
    return { recorded: [], cut: false };
  }
}

async function recordCanvas(page, out, n, { index, kind, images, code, box, island }) {
  const element = page.locator("canvas").nth(index);
  await element.scrollIntoViewIfNeeded({ timeout: 5_000 });

  const frames = [];
  let firstFrameAt = null;
  const paused = await pause(page);
  try {
    await page.clock.runFor(CANVAS_SETTLE_MS).catch(() => null);
    firstFrameAt = await page.evaluate(() => performance.now()).catch(() => null);
    for (let i = 0; i < CANVAS_FRAMES; i++) {
      if (i) await page.clock.runFor(CANVAS_FRAME_MS).catch(() => null);
      const at = await element.boundingBox();
      if (!at) throw new Error("not on the page");
      const x = Math.max(0, at.x);
      const y = Math.max(0, at.y);
      const clip = {
        x,
        y,
        width: Math.max(1, Math.min(at.x + at.width, WIDTHS[0]) - x),
        height: Math.max(1, Math.min(at.y + at.height, HEIGHT) - y),
      };
      frames.push(PNG.sync.read(await page.screenshot({ clip, caret: "hide" })));
    }
  } finally {
    if (paused) await page.clock.resume().catch(() => null);
  }

  const laid = strip(frames);
  const png = new PNG({ width: laid.width, height: laid.height });
  png.data = Buffer.from(laid.data.buffer, laid.data.byteOffset, laid.data.byteLength);
  const file = `canvases/${n}.png`;
  await writeFile(join(out, file), PNG.sync.write(png));

  const inside = island ? await workerSide(page, island) : null;
  const ports = island ? await Promise.all(island.ports.map((port) => peerSide(page, port))) : [];
  const written = island
    ? islandOf({
        ...island,
        ports,
        loaded: inside?.loaded ?? [],
        fetched: inside?.fetched ?? [],
        drewAfter: inside?.drewAfter ?? null,
        firstFrameAt,
      })
    : null;

  return {
    n,
    kind: inside?.kind ?? kind,
    box,
    images: written ? [...new Set([...images, ...islandImages(written)])].slice(0, 20) : images,
    code: inside ? [...code, ...inside.code] : code,
    ...(written ? { island: written } : {}),
    moving: moving(frames),
    blank: frames.every(isBlank),
    colors: colors(frames[0]).map((share) => Number(share.toFixed(3))),
    frames: file,
  };
}

// What the worker probe saw of an island's canvas, from the worker started
// with the island's URL that drew one.
async function workerSide(page, island) {
  for (const seen of await probed(page, island.worker.url)) {
    const canvas = seen.canvases?.[island.canvas ?? 0];
    if (canvas || seen.loaded.length) {
      return {
        kind: canvas?.kind ?? null,
        code: canvas?.code ?? [],
        drewAfter: canvas?.drewAfter ?? null,
        loaded: seen.loaded,
        fetched: seen.fetched ?? [],
      };
    }
  }
  process.stderr.write(`island ${island.worker.url}: the worker probe was not reached\n`);
  return null;
}

// An island's port with what its peer worker, the one holding the
// channel's other end, loaded.
async function peerSide(page, { traffic, peer }) {
  if (!peer) return { traffic };
  const [seen] = await probed(page, peer.worker.url);
  if (!seen) process.stderr.write(`peer ${peer.worker.url}: the worker probe was not reached\n`);
  return { traffic, peer: { ...peer, loaded: seen?.loaded ?? [], fetched: seen?.fetched ?? [] } };
}

async function probed(page, url) {
  const found = [];
  for (const worker of page.workers()) {
    if (worker.url().split("#")[0] !== url.split("#")[0]) continue;
    const seen = await worker.evaluate(() => self.__lagrangeWorker?.() ?? null).catch(() => null);
    if (seen && (!seen.url || seen.url === url)) found.push(seen);
  }
  return found;
}

function islandImages(island) {
  const urls = [];
  const walk = (value) => {
    if (!value || typeof value !== "object") return;
    if (typeof value.$image === "string") return void urls.push(value.$image);
    for (const item of Object.values(value)) walk(item);
  };
  for (const { data } of island.messages) walk(data);
  for (const { traffic } of island.ports) for (const { data } of traffic) walk(data);
  return urls;
}

// A worker's script, fulfilled with the worker probe ahead of its own code.
async function probeWorker(route) {
  try {
    const response = await route.fetch();
    const body = Buffer.concat([WORKER_PREFIX, await response.body()]);
    return await route.fulfill({ response, body });
  } catch (error) {
    process.stderr.write(`worker probe ${route.request().url()}: ${firstLine(error.message)}\n`);
    return route.continue().catch(() => null);
  }
}

async function record(response, responses, out, maxBody) {
  const request = response.request();
  const headers = response.headers();
  const entry = {
    index: responses.length,
    url: response.url(),
    type: request.resourceType(),
    status: response.status(),
    content_type: headers["content-type"] ?? null,
    size: headers["content-length"] ? Number(headers["content-length"]) : null,
    refused: headers["x-lagrange-refused"] ?? null,
    hash: null,
    body: null,
  };
  responses.push(entry);

  // A body past the cap is not read at all, and stays linked to its source.
  if (entry.size !== null && entry.size > maxBody) return;
  if (entry.status >= 300 && entry.status < 400) return;

  try {
    let body = await response.body();
    if (body.subarray(0, WORKER_PREFIX.length).equals(WORKER_PREFIX)) body = body.subarray(WORKER_PREFIX.length);
    entry.size = body.length;
    entry.hash = sha256(body);
    if (body.length <= maxBody) {
      entry.body = `responses/${entry.hash}`;
      await writeFile(join(out, entry.body), body);
    }
  } catch {
    // A body the browser no longer holds (a redirect, an aborted load).
  }
}

// A body past the cap is never stored, but the adapter still names it by its
// hash, so it is fetched once more through the same proxy and hashed as it
// streams by. The platform links it from its source.
const HASH_LIMIT_FACTOR = 8;

async function hashOversized(page, responses, maxBody, left) {
  for (const entry of responses) {
    if (entry.hash || entry.status < 200 || entry.status >= 300) continue;
    if (entry.size === null || entry.size <= maxBody) continue;
    if (entry.size > maxBody * HASH_LIMIT_FACTOR) continue;
    if (left() <= 0) return false;
    try {
      const response = await page.request.get(entry.url, { timeout: Math.max(1, Math.min(LOAD_MS, left())) });
      if (response.ok()) entry.hash = sha256(await response.body());
      await response.dispose();
    } catch {
      // Left without a hash: the adapter's placeholder for it stays unresolved.
    }
  }
  return true;
}

// The checks that make a page uncapturable (D1): a refusal, a sign-in wall,
// a bot check that does not let the browser through, a CAPTCHA. The capture
// goes on without the page. A 401, 403, 429 or 503 on a page that is no
// sign-in is given `CHALLENGE_MS` to become a 2xx document, the way a bot
// check's script reloads the page once it has set its cookie.
async function judge(page, url, main, { documents, idle }) {
  const status = main ? main.status() : null;
  const headers = main ? main.headers() : {};
  const refused = headers["x-lagrange-refused"];

  if (refused) return { failure: `the platform refused the site's address (${refused})` };

  if (CHALLENGE_STATUSES.includes(status)) {
    if (headers["www-authenticate"] || (await signInForm(page, url)))
      return { failure: `the site answered ${status}: sign-in required` };

    const passed = await challengePassed(page, documents, idle);
    if (!passed) {
      if (await captcha(page)) return { failure: "the site answered with a CAPTCHA" };
      return { failure: `the site's bot check did not let the browser through (it answered ${status})` };
    }
    main = passed;
  }

  const final = main ? main.status() : null;
  if (final !== null && final >= 400) return { failure: `the site answered ${final}` };

  if (documentOf(page.url()) !== documentOf(url) && (await signInForm(page, url)))
    return { failure: `redirected to a sign-in form at ${page.url()}` };

  if (await captcha(page)) return { failure: "the site answered with a CAPTCHA" };

  return { main };
}

// A password field on the page, or a redirect to a sign-in path.
async function signInForm(page, url) {
  const password = (await page.locator('input[type="password"]').count().catch(() => 0)) > 0;
  const final = page.url();
  const redirected = documentOf(final) !== documentOf(url);
  return password || (redirected && SIGN_IN_PATH.test(new URL(final).pathname));
}

async function captcha(page) {
  const found = (await page.locator(CAPTCHA).count().catch(() => 0)) > 0;
  const title = await page.title().catch(() => "");
  return found || /just a moment|attention required/i.test(title);
}

// The first 2xx main document, once it has loaded, or null after `CHALLENGE_MS`.
async function challengePassed(page, documents, idle) {
  const start = Date.now();
  while (Date.now() - start < CHALLENGE_MS) {
    const ok = documents.find((response) => response.status() >= 200 && response.status() < 300);
    if (ok) {
      await page.waitForLoadState("load", { timeout: LOAD_MS }).catch(() => null);
      await stopAutoplay(page);
      await idle();
      return ok;
    }
    await page.waitForTimeout(250).catch(() => null);
  }
  return null;
}

// Whether the page was scrolled to its end before the scroll budget or the
// deadline ran out.
async function scrollToEnd(page, idle, left) {
  const until = Date.now() + SCROLL_BUDGET_MS;
  let reached = false;
  for (let step = 0; step < SCROLL_STEPS; step++) {
    if (Date.now() >= until || left() <= 0) break;
    const done = await page.evaluate(() => {
      const bottom = document.documentElement.scrollHeight - window.innerHeight;
      if (window.scrollY >= bottom - 1) return true;
      window.scrollBy(0, window.innerHeight);
      return false;
    });
    await idle({ settle: true, max: SCROLL_IDLE_MAX_MS });
    if (done) {
      reached = true;
      break;
    }
  }
  await page.evaluate(() => window.scrollTo(0, 0));
  await idle({ max: SCROLL_IDLE_MAX_MS });
  return reached;
}

// The stylesheets as served, and the inline ones as written.
async function stylesheetsOf(page, responses, out) {
  const { linked, inline } = await page.evaluate(() => ({
    linked: [...document.querySelectorAll('link[rel~="stylesheet"][href]')].map((l) => l.href),
    inline: [...document.querySelectorAll("style")].map((s) => s.textContent),
  }));

  const served = [];
  for (const href of linked) {
    const entry = responses.find((r) => r.url === href && r.body);
    const text = entry ? await readFile(join(out, entry.body), "utf8").catch(() => null) : null;
    served.push({ url: href, text });
  }

  return [...served, ...inline.map((text) => ({ url: null, text }))];
}

// What the page's own markup and stylesheets name, for the assets a capture
// at one width never loads: another srcset candidate or `<picture>` source
// (a dark logo), a background in another media query, an `@font-face` file,
// an SVG sprite, a video's poster, a lazy image's `data-src`. Each URL no
// response holds yet is fetched once through the same proxy, with the
// page's cookies, and recorded as a response with `referenced: true`.
const REFERENCED_MAX = 200;
const REFERENCED_PARALLEL = 6;
const REFERENCED_MS = 15_000;

// False when the deadline left some of them unfetched.
async function fetchReferenced(page, { responses, out, maxBody, left }) {
  const named = await referencedUrls(page, responses, out);
  const known = new Set(responses.map((entry) => documentOf(entry.url)));
  const wanted = named.filter(({ url }) => !known.has(url)).slice(0, REFERENCED_MAX);

  let next = 0;
  const worker = async () => {
    while (next < wanted.length && left() > 0) {
      const { url, kind } = wanted[next++];
      await fetchOne(page, { url, kind, responses, out, maxBody, timeout: Math.max(1, Math.min(REFERENCED_MS, left())) });
    }
  };
  await Promise.all(Array.from({ length: REFERENCED_PARALLEL }, worker));
  return next >= wanted.length;
}

async function fetchOne(page, { url, kind, responses, out, maxBody, timeout }) {
  const entry = {
    index: responses.length,
    url,
    type: kind,
    status: null,
    content_type: null,
    size: null,
    refused: null,
    hash: null,
    body: null,
    referenced: true,
  };
  responses.push(entry);

  try {
    const response = await page.context().request.get(url, {
      timeout,
      headers: { Referer: page.url() },
      maxRedirects: 5,
    });
    const headers = response.headers();
    entry.status = response.status();
    entry.content_type = headers["content-type"] ?? null;
    entry.refused = headers["x-lagrange-refused"] ?? null;
    const length = headers["content-length"] ? Number(headers["content-length"]) : null;

    if (response.ok() && (length === null || length <= maxBody * HASH_LIMIT_FACTOR)) {
      const body = await response.body();
      entry.size = body.length;
      entry.hash = sha256(body);
      if (body.length <= maxBody) {
        entry.body = `responses/${entry.hash}`;
        await writeFile(join(out, entry.body), body);
      }
    } else {
      entry.size = length;
    }
    await response.dispose();
  } catch (error) {
    entry.error = firstLine(error.message);
  }
}

// `[{url, kind}]`, each URL once, fragment dropped, `http(s)` only.
async function referencedUrls(page, responses, out) {
  const found = await page.evaluate(() => {
    const urls = [];
    const add = (value, kind) => {
      const bare = String(value || "").trim().replace(/^url\(\s*['"]?|['"]?\s*\)$/g, "");
      if (bare) urls.push({ value: bare, kind, base: document.baseURI });
    };
    const srcset = (value, kind) =>
      (value || "")
        .split(/,\s+(?=\S)/)
        .map((candidate) => candidate.trim().split(/\s+/)[0])
        .forEach((url) => add(url, kind));
    const lazy = ["data-src", "data-lazy", "data-lazy-src", "data-original", "data-bg", "data-background", "data-background-image"];

    document.querySelectorAll("img").forEach((img) => {
      add(img.getAttribute("src"), "image");
      srcset(img.getAttribute("srcset"), "image");
      srcset(img.getAttribute("data-srcset"), "image");
      lazy.forEach((name) => add(img.getAttribute(name), "image"));
    });
    document.querySelectorAll("picture source").forEach((source) => {
      srcset(source.getAttribute("srcset"), "image");
      srcset(source.getAttribute("data-srcset"), "image");
    });
    document.querySelectorAll("video, audio").forEach((media) => {
      add(media.getAttribute("src"), "media");
      add(media.getAttribute("poster"), "image");
      media.querySelectorAll("source").forEach((source) => add(source.getAttribute("src"), "media"));
    });
    document.querySelectorAll("svg use, svg image").forEach((el) => {
      add(el.getAttribute("href") || el.getAttribute("xlink:href"), "image");
    });
    document
      .querySelectorAll('link[rel~="icon"], link[rel="apple-touch-icon"], link[rel="mask-icon"], link[rel="preload"][as="image"], link[rel="preload"][as="font"]')
      .forEach((link) => add(link.getAttribute("href"), link.getAttribute("as") === "font" ? "font" : "image"));
    document.querySelectorAll("[data-bg], [data-background], [data-background-image]").forEach((el) => {
      lazy.slice(4).forEach((name) => add(el.getAttribute(name), "image"));
    });

    const styles = [];
    document.querySelectorAll("[style]").forEach((el) => styles.push({ text: el.getAttribute("style"), base: document.baseURI }));
    document.querySelectorAll("style").forEach((el) => styles.push({ text: el.textContent, base: document.baseURI }));
    return { urls, styles };
  });

  // The stylesheets as served, each read against its own URL.
  const sheets = [...found.styles];
  for (const entry of responses) {
    if (!entry.body || !/css/i.test(entry.content_type || "")) continue;
    const text = await readFile(join(out, entry.body), "utf8").catch(() => null);
    if (text) sheets.push({ text, base: entry.url });
  }
  for (const { text, base } of sheets) {
    for (const { value, kind } of cssUrls(text)) found.urls.push({ value, kind, base });
  }

  const seen = new Set();
  const named = [];
  for (const { value, kind, base } of found.urls) {
    const url = resolved(value, base);
    if (!url || seen.has(url)) continue;
    seen.add(url);
    named.push({ url, kind });
  }
  return named;
}

// Every `url(...)` in a stylesheet's text but its `@import`s, with the kind
// the file extension says (a font in `@font-face`, else an image).
function cssUrls(text) {
  const urls = [];
  const pattern = /(@import\s+)?url\(\s*(['"]?)([^'")]+?)\2\s*\)/gi;
  for (const match of String(text).matchAll(pattern)) {
    if (match[1]) continue;
    const value = match[3].trim();
    const kind = /\.(woff2?|ttf|otf|eot)(\?|#|$)/i.test(value) ? "font" : "image";
    urls.push({ value, kind });
  }
  return urls;
}

function resolved(value, base) {
  if (!value || /^(data|blob|javascript|about|mailto|tel):/i.test(value) || value.startsWith("#")) return null;
  try {
    const url = new URL(value, base);
    if (url.protocol !== "http:" && url.protocol !== "https:") return null;
    url.hash = "";
    return url.toString();
  } catch {
    return null;
  }
}

// The widgets, then the bare controls, clicked at the widest width; one
// hidden there (a menu toggle shown only on a phone) is tried at each
// narrower width in turn and clicked where it shows (`width`).
async function clickWidgets(page, { idle, responses, pending, navigations, left }) {
  const candidates = await page.evaluate(
    ([widgets, controls]) => {
      const pathTo = (el) => {
        if (el.id && document.querySelectorAll(`#${CSS.escape(el.id)}`).length === 1)
          return `#${CSS.escape(el.id)}`;
        const parts = [];
        for (let node = el; node && node.nodeType === 1 && node !== document.body; node = node.parentElement) {
          if (node.id && document.querySelectorAll(`#${CSS.escape(node.id)}`).length === 1) {
            parts.unshift(`#${CSS.escape(node.id)}`);
            return parts.join(" > ");
          }
          const same = [...node.parentElement.children].filter((c) => c.tagName === node.tagName);
          parts.unshift(`${node.tagName.toLowerCase()}:nth-of-type(${same.indexOf(node) + 1})`);
        }
        return ["body", ...parts].join(" > ");
      };

      const kindOf = (el) => {
        const role = el.getAttribute("role");
        if (role === "tab") return "tabs";
        if (role === "menu" || role === "menubar" || el.hasAttribute("aria-haspopup")) return "menu";
        if (role === "listbox" || role === "combobox") return "select";
        if (role === "dialog") return "dialog";
        if (el.closest('[aria-roledescription="carousel"]') || el.matches("[data-slide],[data-bs-slide]"))
          return "carousel";
        if (el.tagName === "SUMMARY" || el.hasAttribute("aria-expanded")) return "disclosure";
        return "toggle";
      };

      const marked = [...document.querySelectorAll(widgets)];
      const bare = [...document.querySelectorAll(controls)].filter(
        (el) => !el.closest("form") && !marked.some((w) => w === el || w.contains(el)),
      );
      return [...marked, ...bare].map((el) => ({
        selector: pathTo(el),
        kind: kindOf(el),
        role: el.getAttribute("role"),
        tag: el.tagName.toLowerCase(),
        label: (el.getAttribute("aria-label") || el.textContent || "").trim().slice(0, 80),
      }));
    },
    [WIDGETS, CONTROLS],
  );

  const widgets = [];
  const unclicked = [];
  const start = Date.now();
  const spent = () =>
    left() <= 0 ? "deadline" : widgets.length >= CLICKS || Date.now() - start >= CLICK_BUDGET_MS ? "budget" : null;

  // ⚠️ A click can start a navigation the page is still in; the DOM is read
  // once it has loaded.
  const content = async () => {
    for (let k = 0; k < 3; k++) {
      try {
        return await page.content();
      } catch {
        await page.waitForLoadState("load", { timeout: 10_000 }).catch(() => null);
      }
    }
    return "";
  };

  const click = async (candidate, width) => {
    const locator = page.locator(candidate.selector).first();
    const before = await content();
    const mark = responses.length;
    const navigated = navigations.length;
    const at = page.url();

    try {
      await locator.click({ timeout: 3_000 });
    } catch (error) {
      unclicked.push({ ...candidate, reason: `not clickable: ${firstLine(error.message)}` });
      return;
    }
    await idle();
    await settled(pending, left());

    // A click that left the page is a link, not a widget (D3 step 5).
    let link = navigations.length > navigated ? navigations[navigations.length - 1] : null;
    if (!link && documentOf(page.url()) !== documentOf(at)) {
      link = page.url();
      await page.goBack({ waitUntil: "load" }).catch(() => null);
      await idle();
    }

    widgets.push({
      ...candidate,
      width,
      link,
      before,
      after: link ? before : await content(),
      responses: responses.slice(mark).map(({ index, ...entry }) => entry),
    });
  };

  let hidden = [];
  for (const [n, width] of WIDTHS.entries()) {
    const tried = n === 0 ? candidates : hidden;
    hidden = [];
    if (tried.length === 0) break;
    if (n > 0) {
      await page.setViewportSize({ width, height: HEIGHT });
      await idle();
    }
    for (const candidate of tried) {
      const reason = spent();
      if (reason) {
        unclicked.push({ ...candidate, reason });
        continue;
      }
      const shown = await page.locator(candidate.selector).first().isVisible().catch(() => false);
      if (shown) await click(candidate, width);
      else hidden.push(candidate);
    }
  }
  for (const candidate of hidden) unclicked.push({ ...candidate, reason: "hidden" });

  return { widgets, unclicked };
}

const firstLine = (text) => String(text).split("\n")[0].slice(0, 200);

await main();
