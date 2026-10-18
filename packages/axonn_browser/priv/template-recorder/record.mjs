// Records one template document as scroll frames (`browse-the-template-gallery` D4).
//
//   node /opt/recorder/record.mjs [workspace]
//
// Reads `<workspace>/document.html` and writes `<workspace>/frames/NNNN.png`
// (640x360) and `<workspace>/frames.txt`, one "file duration_ms" line per
// frame. The platform encodes them with `img2webp` and `cwebp` afterwards, so
// a smaller encoding never needs a second browser run.
//
// ⚠️ Frames are taken at scroll positions computed from the frame's time, not
// against a wall clock. A slow machine takes longer; it does not take
// different frames. That is what makes two recordings of one digest alike.
import { chromium } from "playwright";
import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { join } from "node:path";

const workspace = process.argv[2] ?? "/workspace";
const VIEW = { width: 1366, height: 768 };
const SCALE = 640 / VIEW.width;
const FRAME_MS = 66;
const SCROLL_MS = 3500;
const HOLD_MS = 1000;
const RETURN_MS = 500;

const ease = (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);

const document = await readFile(join(workspace, "document.html"), "utf8");
const framesDir = join(workspace, "frames");
await rm(framesDir, { recursive: true, force: true });
await mkdir(framesDir, { recursive: true });

const browser = await chromium.launch({ args: ["--disable-gpu", "--font-render-hinting=none"] });

try {
  const page = await browser.newPage({
    viewport: VIEW,
    deviceScaleFactor: SCALE,
    reducedMotion: "reduce",
    colorScheme: "light",
  });

  // Nothing leaves the sandbox (it has no network), and a request that would
  // hang until its timeout is refused at once instead.
  await page.route("**/*", (route) => {
    const url = route.request().url();
    return url.startsWith("data:") || url === "about:blank" ? route.continue() : route.abort();
  });

  await page.setContent(document, { waitUntil: "load", timeout: 30_000 });
  await page.evaluate(async () => {
    await document.fonts.ready;
    await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
  });
  await page.addStyleTag({
    content: "html{scroll-behavior:auto!important}*{caret-color:transparent!important}",
  });

  const scrollHeight = await page.evaluate(() => document.documentElement.scrollHeight);
  const bottom = Math.max(0, Math.min(scrollHeight - VIEW.height, 2 * VIEW.height));

  // [scrollY, duration_ms] per frame.
  const plan = [];
  if (bottom === 0) {
    plan.push([0, SCROLL_MS + HOLD_MS + RETURN_MS]);
  } else {
    for (let t = 0; t < SCROLL_MS; t += FRAME_MS) plan.push([Math.round(bottom * ease(t / SCROLL_MS)), FRAME_MS]);
    plan.push([bottom, HOLD_MS]);
    for (let t = FRAME_MS; t < RETURN_MS; t += FRAME_MS)
      plan.push([Math.round(bottom * (1 - ease(t / RETURN_MS))), FRAME_MS]);
    plan.push([0, FRAME_MS]);
  }

  const lines = [];
  for (const [i, [y, duration]] of plan.entries()) {
    await page.evaluate((y) => window.scrollTo(0, y), y);
    await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));
    const file = `frames/${String(i).padStart(4, "0")}.png`;
    await page.screenshot({ path: join(workspace, file), animations: "disabled", caret: "hide" });
    lines.push(`${file} ${duration}`);
  }

  await writeFile(join(workspace, "frames.txt"), lines.join("\n") + "\n");
  process.stdout.write(`frames ${lines.length} bottom ${bottom}\n`);
} finally {
  await browser.close();
}
