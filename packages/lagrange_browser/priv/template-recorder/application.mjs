// `render.mjs`'s application mode (`agents/FR-232`, `agents/FR-260`): a run's
// own application, loaded as `http://localhost:<port><route>` through the
// platform's pinned egress proxy, the browser sandbox's only way out.
//
// `options.json` `{app: {port, shots: [{route, width, height, scroll,
// reduced_motion, name}]}}` and `--egress <spec>` in; `shots/<name>` and
// `render.json` `{app: [{name, status, console, error}]}` out.
//
// One page load per route, width and motion preference; each scroll position
// of it is a screenshot of that page. A LiveView page is shot once its socket
// has connected, or after CONNECT_MS.
import { mkdir, rm, writeFile } from "node:fs/promises";
import { join } from "node:path";

export const CONNECT_MS = 10_000;
export const LOAD_MS = 20_000;
export const MAX_CONSOLE = 10;
export const CONSOLE_CHARS = 400;

const NAME = /^[A-Za-z0-9][A-Za-z0-9-]{0,120}\.png$/;

// The shots the platform asked for, as far as they can be trusted to name a
// file and a page: anything else is dropped rather than guessed at.
export function plan(app) {
  const port = Number.isInteger(app?.port) && app.port > 0 && app.port < 65536 ? app.port : null;
  const shots = (Array.isArray(app?.shots) ? app.shots : []).filter(
    (shot) =>
      shot &&
      typeof shot.route === "string" &&
      shot.route.startsWith("/") &&
      !shot.route.startsWith("//") &&
      typeof shot.name === "string" &&
      NAME.test(shot.name) &&
      Number.isInteger(shot.width) &&
      shot.width >= 200 &&
      shot.width <= 4000 &&
      Number.isInteger(shot.height) &&
      shot.height >= 200 &&
      shot.height <= 4000,
  );

  const loads = new Map();
  for (const shot of shots) {
    const reduced = shot.reduced_motion === true;
    const key = JSON.stringify([shot.route, shot.width, shot.height, reduced]);
    if (!loads.has(key)) loads.set(key, { route: shot.route, width: shot.width, height: shot.height, reduced, shots: [] });
    const scroll = Number.isFinite(shot.scroll) ? Math.min(1, Math.max(0, shot.scroll)) : 0;
    loads.get(key).shots.push({ name: shot.name, scroll });
  }
  return { port, loads: [...loads.values()] };
}

// Evaluated in the page: no LiveView root, or every root has connected.
export function connected() {
  const views = document.querySelectorAll("[data-phx-main], [data-phx-session]");
  return views.length === 0 || [...views].every((view) => view.classList.contains("phx-connected"));
}

export function line(text) {
  return String(text).slice(0, CONSOLE_CHARS);
}

const scrollTo = (page, fraction) =>
  page.evaluate(async (f) => {
    const root = document.documentElement;
    const top = Math.max(0, Math.max(root.scrollHeight, document.body?.scrollHeight ?? 0) - window.innerHeight);
    window.scrollTo(0, Math.round(f * top));
    window.dispatchEvent(new Event("scroll"));
    await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
    await new Promise((r) => setTimeout(r, 300));
  }, fraction);

async function shoot(browser, port, load, shotsDir) {
  const mobile = load.width < 768;
  const context = await browser.newContext({
    viewport: { width: load.width, height: load.height },
    deviceScaleFactor: 1,
    isMobile: mobile,
    hasTouch: mobile,
    reducedMotion: load.reduced ? "reduce" : "no-preference",
    colorScheme: "light",
  });

  const logged = [];
  const note = (text) => {
    if (logged.length < MAX_CONSOLE) logged.push(line(text));
  };

  try {
    const page = await context.newPage();
    page.on("console", (message) => {
      if (message.type() === "error") note(message.text());
    });
    page.on("pageerror", (error) => note(`Uncaught ${error.message}`));

    let status = null;
    try {
      const response = await page.goto(`http://localhost:${port}${load.route}`, {
        waitUntil: "load",
        timeout: LOAD_MS,
      });
      status = response ? response.status() : null;
      await page.waitForFunction(connected, null, { timeout: CONNECT_MS }).catch(() => {});
      await page.evaluate(async () => {
        await document.fonts.ready;
      });
    } catch (error) {
      return load.shots.map((shot) => ({ name: shot.name, status, console: logged, error: line(error.message) }));
    }

    const out = [];
    for (const shot of load.shots) {
      try {
        await scrollTo(page, shot.scroll);
        await page.screenshot({ path: join(shotsDir, shot.name), caret: "hide" });
        out.push({ name: shot.name, status, console: logged, error: null });
      } catch (error) {
        out.push({ name: shot.name, status, console: logged, error: line(error.message) });
      }
    }
    return out;
  } finally {
    await context.close();
  }
}

export async function renderApplication(workspace, app, proxy, chromium) {
  const { port, loads } = plan(app);
  const shotsDir = join(workspace, "shots");
  await rm(shotsDir, { recursive: true, force: true });
  await mkdir(shotsDir, { recursive: true });

  const report = [];
  if (port && proxy) {
    // `<-loopback>`: Chromium sends `localhost` straight to the loopback of
    // the browser sandbox otherwise, where nothing listens.
    const browser = await chromium.launch({
      proxy: { server: proxy, bypass: "<-loopback>" },
      args: ["--proxy-bypass-list=<-loopback>", "--font-render-hinting=none"],
    });
    try {
      for (const load of loads) report.push(...(await shoot(browser, port, load, shotsDir)));
    } finally {
      await browser.close();
    }
  } else {
    const error = port ? "no egress to the application" : "no application port";
    for (const load of loads) for (const shot of load.shots) report.push({ name: shot.name, status: null, console: [], error });
  }

  await writeFile(join(workspace, "render.json"), JSON.stringify({ app: report }));
  process.stdout.write(`app shots ${report.filter((shot) => !shot.error).length} of ${report.length}\n`);
}
