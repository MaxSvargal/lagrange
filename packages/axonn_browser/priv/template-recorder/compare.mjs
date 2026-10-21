// Compares an adapted page with its source's screenshots
// (`capture-a-site-as-a-template` D8, `Axonn.Design.Capture.Comparison`,
// `design/FR-280`, `design/FR-281`).
//
//   node /opt/recorder/compare.mjs [workspace]
//
// Reads `<workspace>/document.html`, `<workspace>/resources.json`
// ({url => {file, content_type, status}}, files under `resources/`, as
// `render.mjs` reads them), `<workspace>/source/<width>.png`, the source's
// full-page screenshots from `capture.mjs`, and, when the capture recorded
// them, `<workspace>/source/styles/<width>.json`, its facts. For each width
// it has a source for, it renders the document the way `capture.mjs` shot
// the source, with `shoot.mjs`'s browser, context and `shootWidth` (clock
// paused, sliders on their first slide, scrollers unrolled, a pager
// stepped and stacked; `design/FR-292/S4`), and writes:
//
//   * `rendered/<width>.png` and `diff/<width>.png`, for review;
//   * `facts/<width>.json`, the rendering's facts (`collectFacts`), read at
//     the moment the rendering shows, which `Axonn.Design.Capture.Causes`
//     matches with the source's, with `canvases`: `[{source_i, verdict,
//     share, moving}]`, each source canvas (a `canvas` element of the
//     source's facts, in order) judged against the rendering's canvas in
//     the same place in order (`canvas.mjs`'s `verdict`, `design/FR-303`):
//     the source's frame cut from its screenshot, whether it moves from
//     `<workspace>/source/canvases.json` (the capture's), and the
//     rendering's clipped twice, `CANVAS_GAP_MS` of page time apart;
//   * `crops/<width>-<section>-<n>-{source,rendered}.png`, each source
//     section and where the rendering drew it, at full resolution in pieces
//     of at most 1000 rows (`sectionCrops`), for a fix step's pictures;
//   * `<workspace>/crops.json`, `{crops: [{file, width, section, piece, y,
//     h, rendered_y, mismatch}]}`: each pair by its file name's stem
//     (`<width>-<section>-<n>`), its rows in the source (`y`, `h`) and the
//     rendering (`rendered_y`), and the share of its pixels that differ
//     once aligned (`cropMismatch`), for a step to be shown the pairs that
//     differ most (design.md D2);
//   * `<workspace>/compare.json`:
//
//   {version: 2, widths: {<width>: {mismatch, width, height, differing,
//    masked, canvases}}, blocked: [url], errors: [message]}
//
//   rewritten after every width, so a run stopped by its time limit leaves
//   the widths it finished (`Capture.Comparison` keeps them,
//   `design/FR-303/S3`).
//
// `mismatch` is the share of the source's unmasked pixels that differ once
// each 120-row band is aligned with the rendering within `SEARCH_ROWS` (60)
// of the band above (`structure.mjs`): a few rows of drift are forgiven, a
// section that sits 150 px lower costs its pixels. `masked` is the share of the
// source left out: canvases, frames, videos, maps, animation players (a
// canvas is judged by what it draws instead, in `canvases`). The
// structural share is not made here: `Capture.Comparison` writes it into
// each width from the causes.
//
// The page's time is the clock's: the scroll pass and a canvas's frames step
// it with `runFor` under `pause`, so a run takes the same page time on a
// slow host. Each width gets its share of `DEADLINE_MS` left; a width past
// its share is closed and named in `errors`, and the next one goes on.
//
// ⚠️ The sandbox has no network, as for `render.mjs`: every request is
// answered from the map or aborted at once.
import pixelmatch from "pixelmatch";
import { PNG } from "pngjs";
import { mkdir, readFile, readdir, rm, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { verdict } from "./canvas.mjs";
import { HEIGHT, contextOptions, installClock, launch, pause, shootWidth, stopAutoplay } from "./shoot.mjs";
import { alignedDiff, cropMismatch, masksOf, shotPair } from "./structure.mjs";

const workspace = process.argv[2] ?? "/workspace";
const DOC_URL = "https://document.axonn.invalid/";
// Past this many rows a page is cut: the diff of a 30 000 px page is not
// what the operator is looking for, and the PNG would not fit in memory.
const MAX_HEIGHT = 12_000;
// The whole run's time, from `Capture.Comparison` (its limit less room for
// the browser's start and the files' writing).
const DEADLINE_MS = Number(process.argv[3]) || 150_000;
const FILM_SCROLL_MS = 250;
const FILM_PIXEL_THRESHOLD = 0.1;
const FILM_QUALITY = 80;
const FILM_MIN_LEFT_MS = 10_000;
// The page time between a scroll step, and between a canvas's two frames.
const SCROLL_STEP_MS = 60;
const CANVAS_GAP_MS = 600;

const readJson = async (path) => {
  try {
    return JSON.parse(await readFile(path, "utf8"));
  } catch {
    return null;
  }
};

const writePng = (path, { width, height, data }) => {
  const png = new PNG({ width, height });
  png.data = Buffer.from(data.buffer, data.byteOffset, data.byteLength);
  return writeFile(path, PNG.sync.write(png));
};

const html = await readFile(join(workspace, "document.html"));
const written = JSON.parse(await readFile(join(workspace, "resources.json"), "utf8").catch(() => "{}"));
const resources = {};
for (const [url, entry] of Object.entries(written)) {
  resources[url] = entry;
  try {
    resources[new URL(url, DOC_URL).href] = entry;
  } catch {}
}

const widths = (await readdir(join(workspace, "source")).catch(() => []))
  .map((name) => /^(\d+)\.png$/.exec(name)?.[1])
  .filter(Boolean)
  .map(Number)
  .sort((a, b) => b - a);

await rm(join(workspace, "tiles"), { recursive: true, force: true });
for (const dir of ["rendered", "diff", "facts", "crops"]) {
  await rm(join(workspace, dir), { recursive: true, force: true });
  await mkdir(join(workspace, dir), { recursive: true });
}

const blocked = new Set();
const errors = [];
const results = {};
// Per width: whether the first screen drew and what the page raised before
// it was shown (`design/FR-418`: a shipped page that fails here is rebuilt).
const firstPaint = {};
let motion = null;

const fulfil = async (route) => {
  const url = route.request().url();
  if (url.startsWith("data:") || url.startsWith("blob:") || url === "about:blank") return route.continue();
  if (url === DOC_URL) {
    return route.fulfill({ status: 200, contentType: "text/html; charset=utf-8", body: html });
  }
  const bare = url.split("#")[0];
  const hit = resources[bare] ?? resources[bare.replace(/^https:/, "http:")];
  if (!hit) {
    blocked.add(url);
    return route.abort("blockedbyclient");
  }
  return route.fulfill({
    status: hit.status ?? 200,
    contentType: hit.content_type ?? "application/octet-stream",
    headers: { "access-control-allow-origin": "*" },
    body: await readFile(join(workspace, hit.file)),
  });
};

const sourceCanvases = (await readJson(join(workspace, "source", "canvases.json"))) ?? [];

const writeReport = async () => {
  await writeFile(join(workspace, "crops.json"), JSON.stringify({ crops }));
  await writeFile(
    join(workspace, "compare.json"),
    JSON.stringify({
      version: 2,
      widths: results,
      blocked: [...blocked],
      errors,
      first_paint: firstPaint,
      ...(motion ? { motion } : {}),
    }),
  );
};

const note = (width, message) => {
  if (errors.length < 10) errors.push(`${width}: ${String(message).slice(0, 300)}`);
};

// One pass down the page in its own time, as `capture.mjs` scrolled the
// source, so a reveal on scroll shows in both.
async function scrollPass(page) {
  const paused = await pause(page);
  try {
    const limit = await page.evaluate(() => Math.min(document.documentElement.scrollHeight, 30_000));
    const step = Math.round(HEIGHT * 0.8);
    for (let y = 0; y < limit; y += step) {
      await page.evaluate((to) => window.scrollTo(0, to), y);
      await page.clock.runFor(SCROLL_STEP_MS).catch(() => null);
    }
    await page.evaluate(() => window.scrollTo(0, 0));
    await page.clock.runFor(300).catch(() => null);
  } finally {
    if (paused) await page.clock.resume().catch(() => null);
  }
}

const canvasesOf = (facts) => (facts?.elements || []).filter((f) => String(f.tag).toLowerCase() === "canvas");

const clip = ({ x, y, w, h }, png) => {
  const left = Math.max(0, Math.min(png.width - 1, Math.round(x)));
  const top = Math.max(0, Math.min(png.height - 1, Math.round(y)));
  const width = Math.max(1, Math.min(png.width - left, Math.round(w)));
  const height = Math.max(1, Math.min(png.height - top, Math.round(h)));
  const data = new Uint8Array(width * height * 4);
  for (let row = 0; row < height; row++) {
    const from = ((top + row) * png.width + left) * 4;
    data.set(png.data.subarray(from, from + width * 4), row * width * 4);
  }
  return { width, height, data };
};

async function renderedFrames(page, fact) {
  if (!fact || fact.w < 1 || fact.h < 1) return null;
  const at = { x: fact.x, y: fact.y, width: fact.w, height: fact.h };
  const paused = await pause(page);
  try {
    const frames = [];
    for (let n = 0; n < 2; n++) {
      if (n) await page.clock.runFor(CANVAS_GAP_MS).catch(() => null);
      const png = await page.screenshot({ fullPage: true, clip: at, caret: "hide" });
      frames.push(PNG.sync.read(png));
    }
    return frames;
  } catch {
    return null;
  } finally {
    if (paused) await page.clock.resume().catch(() => null);
  }
}

// Each source canvas judged against the rendering's in the same order.
async function judgeCanvases(page, source, sourceFacts, renderedFacts) {
  const verdicts = [];
  const rendered = canvasesOf(renderedFacts);
  for (const [k, fact] of canvasesOf(sourceFacts).entries()) {
    if (fact.w < 64 || fact.h < 64 || fact.y >= source.height) continue;
    const sourceFrame = clip(fact, source);
    const frames = await renderedFrames(page, rendered[k]);
    const judged = verdict([sourceFrame], frames, { sourceMoving: sourceCanvases[k]?.moving === true });
    verdicts.push({ source_i: fact.i, ...judged });
  }
  return verdicts;
}

const timeout = (ms) =>
  new Promise((_, reject) => setTimeout(() => reject(new Error("not compared: the comparison ran out of time")), ms).unref());

const started = performance.timeOrigin;
const browser = await launch();
const crops = [];

try {
  for (const [index, width] of widths.entries()) {
    const context = await browser.newContext(contextOptions(browser, width));
    const share = (DEADLINE_MS - (Date.now() - started)) / (widths.length - index);
    try {
      // A width past its share goes on until its context closes: its end is
      // not waited for.
      const work = compareWidth(context, width);
      work.catch(() => null);
      await Promise.race([work, timeout(Math.max(0, share))]);
    } catch (error) {
      note(width, error.message);
    } finally {
      await context.close().catch(() => null);
    }
    await writeReport();
  }
  await compareFilm(browser, widths[0]);
} catch (error) {
  note("film", error.message);
} finally {
  await browser.close();
}

await writeReport();
process.stdout.write(`compared ${Object.keys(results).length} blocked ${blocked.size}\n`);

// The source's scroll film (`<workspace>/source/film.json` and
// `source/film/<offset>.jpg`, from `film.mjs`'s `offsets`) taken again of the
// adaptation at the same offsets, as `capture.mjs`'s `recordFilm` took it, and
// each pair's pixelmatch share written under `motion.distances`
// (`design/FR-420`). Never a score: `Capture.Comparison.with_motion` turns it
// into a cause.
async function decodeJpeg(page, bytes) {
  const decoded = await page.evaluate(async (base64) => {
    const blob = await (await fetch(`data:image/jpeg;base64,${base64}`)).blob();
    const bitmap = await createImageBitmap(blob);
    const canvas = new OffscreenCanvas(bitmap.width, bitmap.height);
    const context = canvas.getContext("2d");
    context.drawImage(bitmap, 0, 0);
    const { data } = context.getImageData(0, 0, bitmap.width, bitmap.height);
    return { width: bitmap.width, height: bitmap.height, data: Array.from(data) };
  }, bytes.toString("base64"));
  return { width: decoded.width, height: decoded.height, data: Uint8Array.from(decoded.data) };
}

async function compareFilm(browser, width) {
  const film = await readJson(join(workspace, "source", "film.json"));
  if (!film || !Array.isArray(film.offsets) || film.offsets.length === 0 || width === undefined) return;
  if (DEADLINE_MS - (Date.now() - started) < FILM_MIN_LEFT_MS) {
    note("film", "not compared: the comparison ran out of time");
    return;
  }

  const context = await browser.newContext(contextOptions(browser, width));
  try {
    await context.route("**/*", fulfil);
    const page = await context.newPage();
    const decoder = await context.newPage();
    await decoder.goto("about:blank");
    await installClock(page);
    await page.goto(DOC_URL, { waitUntil: "load", timeout: 30_000 });
    await stopAutoplay(page);
    await page.evaluate(async () => {
      await document.fonts.ready;
    });
    await page.setViewportSize({ width, height: HEIGHT });
    const paused = await pause(page);

    const distances = [];
    for (const offset of film.offsets) {
      if (DEADLINE_MS - (Date.now() - started) < 1_000) break;
      const sourceJpeg = await readFile(join(workspace, "source", "film", `${offset}.jpg`)).catch(() => null);
      if (!sourceJpeg) continue;
      await page.evaluate((top) => window.scrollTo({ top, behavior: "instant" }), offset);
      if (paused) await page.clock.runFor(FILM_SCROLL_MS).catch(() => null);
      else await page.waitForTimeout(FILM_SCROLL_MS);
      const mine = await page.screenshot({ type: "jpeg", quality: FILM_QUALITY });
      const a = await decodeJpeg(decoder, sourceJpeg);
      const b = await decodeJpeg(decoder, mine);
      const distance =
        a.width !== b.width || a.height !== b.height
          ? 1
          : Math.min(1, pixelmatch(a.data, b.data, null, a.width, a.height, { threshold: FILM_PIXEL_THRESHOLD }) / (a.width * a.height));
      distances.push({ offset, distance: Number(distance.toFixed(4)) });
    }
    if (paused) await page.clock.resume().catch(() => null);
    motion = { distances };
  } finally {
    await context.close().catch(() => null);
  }
}

// A first screen is blank when every pixel of it is the one colour.
function blank({ width, height, data }, rows = HEIGHT) {
  const end = Math.min(height, rows) * width * 4;
  for (let i = 4; i < end; i += 4) {
    if (
      Math.abs(data[i] - data[0]) > 2 ||
      Math.abs(data[i + 1] - data[1]) > 2 ||
      Math.abs(data[i + 2] - data[2]) > 2
    ) {
      return false;
    }
  }
  return true;
}

async function compareWidth(context, width) {
    await context.route("**/*", fulfil);
    const page = await context.newPage();
    const early = [];
    let loaded = false;
    page.on("pageerror", (error) => {
      const message = String(error.message).slice(0, 300);
      if (!loaded && early.length < 5) early.push(message);
      if (errors.length < 10) errors.push(`${width}: ${message}`);
    });
    await installClock(page);

    await page.goto(DOC_URL, { waitUntil: "load", timeout: 30_000 });
    loaded = true;
    await stopAutoplay(page);
    await page.evaluate(async () => {
      await document.fonts.ready;
    });
    await scrollPass(page);

    // Shot as `capture.mjs` shot the source: clock paused, sliders on
    // their first slide, scrollers unrolled, a pager stacked.
    const file = `rendered/${width}.png`;
    const shot = await shootWidth(page, width, {
      log: (line) => errors.length < 10 && errors.push(`${width}: ${line}`),
    });
    await writeFile(join(workspace, file), shot.png);

    const sourceFacts = await readJson(join(workspace, "source", "styles", `${width}.json`));
    const renderedFacts = shot.facts;
    const sourceMasks = masksOf(sourceFacts);
    const renderedMasks = masksOf(renderedFacts);

    const pair = shotPair(
      PNG.sync.read(await readFile(join(workspace, "source", `${width}.png`))),
      PNG.sync.read(shot.png),
      sourceFacts,
      renderedFacts,
      { width, rows: MAX_HEIGHT },
    );
    const { source, rendered } = pair;
    firstPaint[width] = { blank: !blank(source) ? blank(rendered) : false, errors: early };
    const pixels = alignedDiff(source, rendered, { sourceMasks, renderedMasks });
    const diffImage = { width: source.width, height: source.height, data: pixels.diff };
    await writePng(join(workspace, "diff", `${width}.png`), diffImage);

    const canvases = sourceFacts ? await judgeCanvases(page, source, sourceFacts, renderedFacts) : [];
    if (renderedFacts) {
      await writeFile(
        join(workspace, "facts", `${width}.json`),
        JSON.stringify({ ...renderedFacts, canvases }),
      );
    }
    for (const crop of pair.crops) {
      const name = `${width}-${crop.section}-${crop.n}`;
      const at = (side) => join(workspace, "crops", `${name}-${side}.png`);
      const { source: sourcePiece, rendered: renderedPiece } = pair.piece(crop);
      await writePng(at("source"), sourcePiece);
      await writePng(at("rendered"), renderedPiece);
      const mismatch = cropMismatch(sourcePiece, renderedPiece, {
        sourceY: crop.source.y,
        renderedY: crop.rendered.y,
        sourceMasks,
        renderedMasks,
      });
      crops.push({
        file: name,
        width,
        section: crop.section,
        piece: crop.n,
        y: crop.source.y,
        h: crop.source.height,
        rendered_y: crop.rendered.y,
        mismatch: Number(mismatch.toFixed(4)),
      });
    }

    results[width] = {
      mismatch: pixels.mismatch,
      width,
      height: source.height,
      differing: pixels.differing,
      masked: pixels.masked,
      canvases,
    };
}
