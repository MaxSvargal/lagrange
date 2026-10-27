// Renders one design document as viewport slices (`Axonn.Design.Render`).
//
//   node /opt/recorder/render.mjs [workspace]
//
// Reads `<workspace>/document.html` and `<workspace>/resources.json`
// ({url => {file, content_type, status}}, files under `resources/`), writes
// `<workspace>/shots/<viewport>-<n>.png` and `<workspace>/render.json`:
//   {shots: [{name, viewport, width, height, scroll, file}],
//    pages: {<viewport>: {height, sliced}}, blocked: [url], errors: [message]}
//
// With `{check: [widths], crops: {<width>: [x, y, w, h]}}` it measures the
// page instead (`design/FR-422`): one load, resized to each width, writing
// `<workspace>/facts/<width>.json` (`collectFacts`) and, for each width with a
// region, `<workspace>/facts/crop-<width>.png`, the region clamped to the
// viewport's width and to CROP_MAX rows. `render.json` is then
//   {facts: [width], crops: [width], blocked: [url], errors: [message]}.
//
// With `<workspace>/options.json` ({widths, scroll, reduced_motion}) it takes
// one viewport screenshot per width per scroll fraction instead, named
// `w<width>-s<percent>.png`, and writes no `pages`. With `{survey: [widths]}`
// it slices at those widths.
//
// With `{app: {port, shots}}` and `--egress <spec>` it loads a run's own
// application instead (`application.mjs`).
//
// ⚠️ The sandbox has no network. Every request is answered from the
// prefetched map or aborted at once; nothing waits on a timeout. The document
// is served at DOC_URL rather than set with `setContent`, so it has a real
// origin: `about:blank` is opaque, and a script touching `localStorage` there
// throws and takes the page's own boot code with it.
import { chromium } from "playwright";
import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { HEIGHT } from "./shoot.mjs";
import { MAX_ELEMENTS, collectFacts } from "./structure.mjs";
import { renderApplication } from "./application.mjs";
import { proxyServer } from "./relay.mjs";

const workspace = process.argv[2] && !process.argv[2].startsWith("--") ? process.argv[2] : "/workspace";
const egressAt = process.argv.indexOf("--egress");
const egress = egressAt > 0 ? process.argv[egressAt + 1] : null;
const DOC_URL = "https://document.axonn.invalid/";

// Options the platform validated (`Axonn.Design.Port.Tools.RenderPage`);
// checked again here only so a malformed file cannot name a strange shot.
const options = JSON.parse(await readFile(join(workspace, "options.json"), "utf8").catch(() => "null"));
const WIDTHS = [320, 360, 390, 768, 1024, 1280, 1440, 1920, 3840];

if (options?.app) {
  await renderApplication(workspace, options.app, egress ? await proxyServer(egress) : null, chromium);
  process.exit(0);
}

// The survey slices the page top to bottom at one desktop and one phone
// width: `options.survey` names them, else 1440 and 390.
const surveyed = options && Array.isArray(options.survey) ? options.survey.filter((w) => WIDTHS.includes(w)) : [];
const desktop = surveyed.find((w) => w >= 768) ?? 1440;
const mobile = surveyed.find((w) => w < 768) ?? 390;
const VIEWPORTS = [
  { viewport: "desktop", width: desktop, height: HEIGHT, slices: 4 },
  { viewport: "mobile", width: mobile, height: HEIGHT, slices: 3 },
];
const asked = options && Array.isArray(options.widths) ? options.widths.filter((w) => WIDTHS.includes(w)) : [];
const fractions = options && Array.isArray(options.scroll) ? options.scroll : [0];
// One shot per whole percent: two fractions that round alike would share a name.
const positions = [
  ...new Map(
    fractions
      .filter(Number.isFinite)
      .map((f) => Math.min(1, Math.max(0, f)))
      .map((f) => [Math.round(f * 100), f]),
  ).values(),
].slice(0, 4);
const reducedMotion = options?.reduced_motion === true ? "reduce" : "no-preference";
const checked = options && Array.isArray(options.check) ? [...new Set(options.check.filter((w) => WIDTHS.includes(w)))] : [];
const regions = options && options.crops && typeof options.crops === "object" ? options.crops : {};
const CROP_MAX = 400;

// A phone under 768 (touch); a 4K screen 2160 tall and shot at half
// scale, so the PNG is 1920 wide; everything else at scale 1. Every width
// but 4K is `HEIGHT` (900) tall, the viewport a capture is compared at
// (`shoot.mjs`), so an agent sees what it is graded on.
const views = asked.length
  ? asked.map((width) => ({
      viewport: width < 768 ? "mobile" : "desktop",
      width,
      height: width >= 2560 ? 2160 : HEIGHT,
      scale: width >= 3840 ? 0.5 : 1,
      positions: positions.length ? positions : [0],
    }))
  : VIEWPORTS.map((view) => ({ ...view, scale: 1 }));

// Lands reveal animations at their end state once the scroll pass has
// triggered them. Added after the pass, not before: an IntersectionObserver
// reveal that never ran has no end state to land on.
const SETTLE_CSS =
  "*,*::before,*::after{animation-delay:0s!important;animation-duration:0s!important;" +
  "transition-delay:0s!important;transition-duration:0s!important}" +
  "html{scroll-behavior:auto!important}*{caret-color:transparent!important}";

const frames = (page) =>
  page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));

const html = await readFile(join(workspace, "document.html"));
// Keyed by the URL as the document wrote it. Re-keyed through the same parser
// Chromium uses, so an escaping difference (a `|` in a Google Fonts query, an
// upper-case host) does not turn a fetched resource into a blocked one.
const written = JSON.parse(await readFile(join(workspace, "resources.json"), "utf8").catch(() => "{}"));
const resources = {};
for (const [url, entry] of Object.entries(written)) {
  resources[url] = entry;
  try {
    resources[new URL(url).href] = entry;
  } catch {}
}

const shotsDir = join(workspace, "shots");
await rm(shotsDir, { recursive: true, force: true });
await mkdir(shotsDir, { recursive: true });

const blocked = new Set();
const errors = [];
const shots = [];
const pages = {};

const fulfil = async (route) => {
  const url = route.request().url();
  if (url.startsWith("data:") || url.startsWith("blob:") || url === "about:blank") return route.continue();
  if (url === DOC_URL) {
    return route.fulfill({ status: 200, contentType: "text/html; charset=utf-8", body: html });
  }

  // The page is https, so Chromium upgrades an `http:` subresource before
  // asking; the map is keyed on what the document wrote.
  const bare = url.split("#")[0];
  const hit = resources[bare] ?? resources[bare.replace(/^https:/, "http:")];
  if (!hit) {
    blocked.add(url);
    return route.abort("blockedbyclient");
  }

  // ⚠️ `access-control-allow-origin`, because a web font is a CORS request:
  // without it Chromium discards a font it was handed and the page renders
  // the fallback, looking exactly like a font that never arrived.
  return route.fulfill({
    status: hit.status ?? 200,
    contentType: hit.content_type ?? "application/octet-stream",
    headers: { "access-control-allow-origin": "*" },
    body: await readFile(join(workspace, hit.file)),
  });
};

// SwiftShader, so a WebGL canvas draws with no GPU: `--disable-gpu` alone
// leaves it blank, and a Three.js hero would look like a missing section.
const browser = await chromium.launch({
  args: [
    "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader",
    "--ignore-gpu-blocklist",
    "--font-render-hinting=none",
  ],
});

// Scrolls to a fraction of the scrollable height and lets scroll-driven
// motion catch up: a scroll event for listeners that missed the jump, two
// frames, then 300 ms for a transition or a scrubbed timeline to land.
const scrollTo = (page, fraction) =>
  page.evaluate(async (f) => {
    const root = document.documentElement;
    const top = Math.max(0, Math.max(root.scrollHeight, document.body?.scrollHeight ?? 0) - window.innerHeight);
    window.scrollTo(0, Math.round(f * top));
    window.dispatchEvent(new Event("scroll"));
    await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
    await new Promise((r) => setTimeout(r, 300));
  }, fraction);

// The page as a person lands on it: loaded, fonts in, one pass down so
// reveals fire, motion settled, back at the top.
const settle = async (page, height) => {
  await page.evaluate(async () => {
    await document.fonts.ready;
  });
  await frames(page);
  await page.evaluate(async (step) => {
    const pause = (ms) => new Promise((r) => setTimeout(r, ms));
    const limit = Math.min(document.documentElement.scrollHeight, 30_000);
    for (let y = 0; y < limit; y += step) {
      window.scrollTo(0, y);
      await pause(80);
    }
    window.scrollTo(0, document.documentElement.scrollHeight);
    await pause(400);
    window.scrollTo(0, 0);
  }, Math.round(height * 0.8));
  await page.addStyleTag({ content: SETTLE_CSS });
  await frames(page);
};

const crop = (region, width) => {
  if (!Array.isArray(region) || region.length !== 4 || !region.every(Number.isFinite)) return null;
  const x = Math.max(0, Math.min(width - 1, Math.round(region[0])));
  const y = Math.max(0, Math.round(region[1]));
  const w = Math.max(1, Math.min(width - x, Math.round(region[2])));
  const h = Math.max(1, Math.min(CROP_MAX, Math.round(region[3])));
  return { x, y, width: w, height: h };
};

const measure = async () => {
  const factsDir = join(workspace, "facts");
  await rm(factsDir, { recursive: true, force: true });
  await mkdir(factsDir, { recursive: true });
  const measured = [];
  const cropped = [];
  const context = await browser.newContext({
    viewport: { width: checked[0], height: HEIGHT },
    deviceScaleFactor: 1,
    reducedMotion: "no-preference",
    colorScheme: "light",
  });
  try {
    await context.route("**/*", fulfil);
    const page = await context.newPage();
    page.on("pageerror", (error) => {
      if (errors.length < 10) errors.push(String(error.message).slice(0, 300));
    });
    await page.goto(DOC_URL, { waitUntil: "load", timeout: 30_000 });
    for (const width of checked) {
      await page.setViewportSize({ width, height: HEIGHT });
      await settle(page, HEIGHT);
      const facts = await page.evaluate(collectFacts, MAX_ELEMENTS);
      await writeFile(join(factsDir, `${width}.json`), JSON.stringify(facts));
      measured.push(width);
      const clip = crop(regions[String(width)], width);
      if (clip) {
        await page.screenshot({ path: join(factsDir, `crop-${width}.png`), clip, fullPage: true, caret: "hide" });
        cropped.push(width);
      }
    }
  } finally {
    await context.close();
  }
  return { measured, cropped };
};

let checkReport = null;
try {
  if (checked.length) checkReport = await measure();
  for (const view of checked.length ? [] : views) {
    const context = await browser.newContext({
      viewport: { width: view.width, height: view.height },
      deviceScaleFactor: view.scale,
      isMobile: view.viewport === "mobile",
      hasTouch: view.viewport === "mobile",
      reducedMotion: view.positions ? reducedMotion : "no-preference",
      colorScheme: "light",
    });

    try {
      await context.route("**/*", fulfil);
      const page = await context.newPage();
      page.on("pageerror", (error) => {
        const where = view.positions ? `${view.width}` : view.viewport;
        if (errors.length < 10) errors.push(`${where}: ${String(error.message).slice(0, 300)}`);
      });

      await page.goto(DOC_URL, { waitUntil: "load", timeout: 30_000 });
      await page.evaluate(async () => {
        await document.fonts.ready;
      });
      await frames(page);

      // One pass down the page, so IntersectionObserver reveals and lazy
      // images fire, then back to the top.
      await page.evaluate(async (step) => {
        const pause = (ms) => new Promise((r) => setTimeout(r, ms));
        const limit = Math.min(document.documentElement.scrollHeight, 30_000);
        for (let y = 0; y < limit; y += step) {
          window.scrollTo(0, y);
          await pause(80);
        }
        window.scrollTo(0, document.documentElement.scrollHeight);
        await pause(400);
        window.scrollTo(0, 0);
      }, Math.round(view.height * 0.8));

      if (view.positions) {
        // Asked-for positions keep the page's own motion running: the
        // designer is looking at it mid-flight, not at its end state.
        for (const fraction of view.positions) {
          await scrollTo(page, fraction);
          const name = `w${view.width}-s${Math.round(fraction * 100)}.png`;
          await page.screenshot({ path: join(shotsDir, name), caret: "hide" });
          shots.push({
            name,
            viewport: view.viewport,
            width: view.width,
            height: view.height,
            scroll: fraction,
            file: `shots/${name}`,
          });
        }
        continue;
      }

      await page.addStyleTag({ content: SETTLE_CSS });
      await page.evaluate(async () => {
        await document.fonts.ready;
      });
      await frames(page);

      const height = await page.evaluate(() =>
        Math.max(document.documentElement.scrollHeight, document.body?.scrollHeight ?? 0),
      );
      const count = Math.max(1, Math.min(view.slices, Math.ceil(height / view.height)));
      pages[view.viewport] = { height, sliced: count * view.height };

      // Slices are viewport screenshots after a scroll, so a fixed or sticky
      // header sits where a person scrolling would see it. The last slice of a
      // page that is not a whole number of viewports is clamped by the browser
      // and overlaps the one before; that is also what a person sees.
      for (let i = 0; i < count; i++) {
        await page.evaluate((y) => window.scrollTo(0, y), i * view.height);
        await frames(page);
        const name = `${view.viewport}-${i + 1}.png`;
        await page.screenshot({ path: join(shotsDir, name), animations: "disabled", caret: "hide" });
        const scroll = Math.min(1, (i * view.height) / Math.max(1, height - view.height));
        shots.push({ name, viewport: view.viewport, width: view.width, height: view.height, scroll, file: `shots/${name}` });
      }
    } finally {
      await context.close();
    }
  }
} finally {
  await browser.close();
}

if (checkReport) {
  const { measured, cropped } = checkReport;
  await writeFile(
    join(workspace, "render.json"),
    JSON.stringify({ facts: measured, crops: cropped, blocked: [...blocked], errors }),
  );
  process.stdout.write(`facts ${measured.length} crops ${cropped.length} blocked ${blocked.size}\n`);
} else {
  await writeFile(
    join(workspace, "render.json"),
    JSON.stringify({ shots, pages, blocked: [...blocked], errors }),
  );
  process.stdout.write(`shots ${shots.length} blocked ${blocked.size}\n`);
}
