// One way of shooting a page, shared by the source's capture
// (`capture.mjs`) and the adaptation's comparison (`compare.mjs`)
// (`let-capture-steps-see-the-page` D3, `design/FR-292`).
//
// Both sides get the same browser (`launch`), the same context
// (`contextOptions`: a 900 px tall desktop viewport, locale, timezone, user
// agent) and the same `shootWidth`, so an adaptation that pages or scrolls
// like its source is unrolled, stepped and stacked like it, and both are
// shot at one frozen moment:
//
//   * `installClock(page)` before `goto`: Playwright's clock, which then
//     runs with real time while the page loads and is scrolled, and the
//     page's repeating timers kept by id;
//   * `stopAutoplay(page)` clears those repeating timers only, so a one-shot
//     timer the page mounts something from (a canvas started when the
//     browser is idle) still fires; `{all: true}` clears every timer;
//   * `shootWidth(page, width)` pauses it, lets the page settle for
//     `SETTLE_MS` of its own time, puts carousels and hand-written sliders
//     on their first slide, finishes running animations and holds new ones,
//     grows an inner scroller, unrolls a transform scroller, steps and
//     stacks a screen pager, reads the facts and THEN takes the screenshot,
//     with no timer able to fire between, and records the coverage. It
//     answers `{png, facts, coverage}` (`png` an encoded PNG buffer,
//     `coverage` a share or null) and leaves the page as it found it, the
//     clock running again;
//   * `pause(page)`: the clock paused, for a caller that steps the page's
//     time itself with `page.clock.runFor`.
import { chromium } from "playwright";
import { PNG } from "pngjs";
import { MAX_ELEMENTS, collectFacts, contentHeight, coverageShare, sameScreen } from "./structure.mjs";

export const HEIGHT = 900;
export const LOCALE = "en-US";
export const ACCEPT_LANGUAGE = "en-US,en;q=0.9,ru;q=0.8";
export const TIMEZONE = "Europe/Berlin";

// The page's own time given to settle once the clock is paused (a resize
// handler's debounce, a library's slide reset).
const SETTLE_MS = 500;
// A screen pager is stepped at most this many screens, each given this much
// of the page's time to finish moving and to take input again (a pager
// commonly ignores the wheel for about a second after a move).
const MAX_SCREENS = 20;
const SCREEN_MS = 2_000;
// Real time for a wheel or key event to reach the page's handler.
const INPUT_MS = 250;

// Chromium's new headless mode, which is the desktop browser without a
// window; a host that has only the headless shell gets that instead.
// `AutomationControlled` off keeps `navigator.webdriver` false, as it is in a
// browser a person runs. The browser's own background calls (updates,
// autofill, translation) are turned down; ⚠️ the full Chromium still asks
// a few Google hosts, and the capture proxy's address rules apply to them as
// to any. `proxy` is the capture's egress; the comparison has none.
export async function launch(proxy = null) {
  const options = {
    args: [
      "--disable-gpu",
      "--font-render-hinting=none",
      "--disable-blink-features=AutomationControlled",
      "--disable-background-networking",
      "--disable-component-update",
      "--disable-domain-reliability",
      "--disable-sync",
      "--no-pings",
      "--disable-features=AutofillServerCommunication,OptimizationHints,Translate,MediaRouter,SafeBrowsingEnhancedProtection",
    ],
    ...(proxy ? { proxy: { server: proxy } } : {}),
  };
  try {
    return await chromium.launch({ ...options, channel: "chromium" });
  } catch {
    return await chromium.launch(options);
  }
}

// The user agent this Chrome version sends on a Linux desktop.
export function userAgent(browser) {
  const major = browser.version().split(".")[0];
  return `Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/${major}.0.0.0 Safari/537.36`;
}

// A context at `width` with what both sides present: a desktop Chrome, a
// language, a timezone, a light colour scheme, no service workers.
export function contextOptions(browser, width) {
  return {
    viewport: { width, height: HEIGHT },
    screen: { width: 1920, height: 1080 },
    userAgent: userAgent(browser),
    locale: LOCALE,
    timezoneId: TIMEZONE,
    colorScheme: "light",
    extraHTTPHeaders: { "Accept-Language": ACCEPT_LANGUAGE },
    serviceWorkers: "block",
  };
}

export async function installClock(page) {
  await page.clock.install();
  await page.addInitScript(keepIntervals);
}

// Runs in the page after the clock: the ids of the repeating timers still
// set, read with the non-enumerable `window.__lagrangeIntervals()`.
function keepIntervals() {
  const ids = new Set();
  const set = window.setInterval;
  const clear = window.clearInterval;
  window.setInterval = function (...args) {
    const id = set.apply(this, args);
    ids.add(id);
    return id;
  };
  window.clearInterval = function (id) {
    ids.delete(id);
    return clear.call(this, id);
  };
  Object.defineProperty(window, "__lagrangeIntervals", { value: () => [...ids] });
}

// Repeating timers cleared (a slider's autoplay), for a page recorded as it
// first showed itself; `all` clears the one-shot ones too, for a carousel
// that autoplays on timeouts. ⚠️ Under Playwright's clock a timer's id
// starts at 1e12, and clearing an animation frame with `clearInterval`
// throws.
export async function stopAutoplay(page, { all = false } = {}) {
  await page
    .evaluate((all) => {
      const ids = !all && window.__lagrangeIntervals ? window.__lagrangeIntervals() : null;
      if (ids) {
        for (const id of ids) window.clearInterval(id);
        return;
      }
      const last = window.setTimeout(() => {}, 0);
      for (let id = last >= 1e12 ? 1e12 : 1; id <= last; id++) {
        try {
          window.clearInterval(id);
        } catch {
          // An animation frame's id.
        }
      }
    }, all)
    .catch(() => null);
}

export async function shootWidth(page, width, { log = () => {} } = {}) {
  const paused = await pause(page);
  try {
    await page.clock.runFor(SETTLE_MS).catch(() => null);
    await resetCarousels(page);
    // Transitions land first: a slide fading out (the last width's reset
    // undone) must not read as shown and then finish hidden.
    await finishAnimations(page);
    await resetSliders(page);
    await hold(page);
    await unclipScroller(page);
    const unrolled = await unrollTransform(page);
    await finishAnimations(page);
    // A pager moves a track with a translate too, but shows one screen at
    // a time: unrolled, the screens below the first stay invisible. It is
    // put back and stepped instead.
    if (unrolled && (await belowFirstScreenHidden(page))) {
      await undo(page, ["__lagrangeUnclipped"]);
      await finishAnimations(page);
    }

    const stacked = await stepScreens(page, width);
    if (stacked) return { png: PNG.sync.write(stacked.png), facts: stacked.facts, coverage: null };

    const facts = await readFacts(page, width, log);
    const png = await page.screenshot({ fullPage: true, animations: "disabled", caret: "hide" });
    const content = await page.evaluate(contentHeight).catch(() => null);
    const coverage = coverageShare(PNG.sync.read(png).height, content);
    return { png, facts, coverage };
  } finally {
    await restore(page);
    if (paused) await page.clock.resume().catch(() => null);
  }
}

// Paused a moment ahead of the page's own now, so the pause is not in the
// past by the time it arrives (the clock runs with real time until then);
// on a slow host, a second later. False when the page has no clock.
// `capture.mjs` and `compare.mjs` pause with it too, to step a canvas's
// frames and the scroll pass in the page's own time.
export async function pause(page) {
  for (const ahead of [100, 2_000]) {
    try {
      const now = await page.evaluate(() => Date.now());
      await page.clock.pauseAt(now + ahead);
      return true;
    } catch {
      // In the past already: once more, further ahead.
    }
  }
  return false;
}

async function readFacts(page, width, log) {
  return page.evaluate(collectFacts, MAX_ELEMENTS).catch((error) => {
    log(`facts at ${width} not read: ${String(error.message).slice(0, 200)}`);
    return null;
  });
}

// Finished transitions and animations end where they were going; infinite
// ones go back to their start (as a screenshot's `animations: "disabled"`
// does), so the facts read what the screenshot then shows.
async function finishAnimations(page) {
  await page
    .evaluate(() => {
      for (const animation of document.getAnimations()) {
        try {
          const { iterations } = animation.effect.getComputedTiming();
          if (Number.isFinite(iterations)) animation.finish();
          else animation.cancel();
        } catch {
          // An animation that cannot finish (no end) is cancelled.
          try {
            animation.cancel();
          } catch {}
        }
      }
    })
    .catch(() => null);
}

// New animations held and transitions made instant while the width is shot;
// `restore` removes the style.
const HOLD_CSS =
  "*,*::before,*::after{animation-play-state:paused!important;transition-duration:0s!important;" +
  "transition-delay:0s!important;caret-color:transparent!important}html{scroll-behavior:auto!important}";

async function hold(page) {
  await page
    .evaluate((css) => {
      const style = document.createElement("style");
      style.setAttribute("data-axonn-hold", "");
      style.textContent = css;
      document.head.appendChild(style);
    }, HOLD_CSS)
    .catch(() => null);
}

// A carousel library's autoplay can run on timeouts; each known one is
// stopped and returned to its first slide.
export async function resetCarousels(page) {
  await stopAutoplay(page, { all: true });
  const reset = await page
    .evaluate(() => {
      let count = 0;
      const each = (selector, fn) =>
        document.querySelectorAll(selector).forEach((el) => {
          try {
            if (fn(el) !== false) count++;
          } catch {
            // A half-built instance stays as it is.
          }
        });

      each(".swiper, .swiper-container", (el) => {
        const swiper = el.swiper;
        if (!swiper) return false;
        swiper.autoplay?.stop?.();
        if (swiper.params?.loop && swiper.slideToLoop) swiper.slideToLoop(0, 0, false);
        else swiper.slideTo(0, 0, false);
      });
      each(".slick-initialized", (el) => {
        const $ = window.jQuery;
        if (!$?.fn?.slick) return false;
        $(el).slick("slickPause");
        $(el).slick("slickGoTo", 0, true);
      });
      each(".splide.is-initialized", (el) => {
        const splide = el.splide;
        if (!splide) return false;
        splide.Components?.Autoplay?.pause?.();
        splide.go(0);
      });
      each(".flickity-enabled", (el) => {
        const flickity = window.Flickity?.data?.(el);
        if (!flickity) return false;
        flickity.stopPlayer?.();
        flickity.select(0, false, true);
      });
      each(".owl-carousel.owl-loaded", (el) => {
        const $ = window.jQuery;
        if (!$) return false;
        $(el).trigger("stop.owl.autoplay").trigger("to.owl.carousel", [0, 0]);
      });
      each(".carousel", (el) => {
        const Carousel = window.bootstrap?.Carousel;
        const carousel = Carousel?.getInstance?.(el);
        if (!carousel) return false;
        carousel.pause();
        carousel.to(0);
      });
      return count;
    })
    .catch(() => 0);
  if (reset > 0) await page.clock.runFor(400).catch(() => page.waitForTimeout(400));
}

// A hand-written slider (`design/FR-292/S5`): its slides are
// `[aria-roledescription=slide]`, `.slide`, or the children of a track
// (`.track`, `.slides`, `.slider__track`, ...). The first is shown, any
// other shown over it is hidden, and a track moved by a translate is put
// back to its start. A library's own slider, reset above, is left alone.
// Every changed element's style attribute is kept for `restore`.
async function resetSliders(page) {
  await page
    .evaluate(() => {
      const changed = (window.__lagrangeSliders = window.__lagrangeSliders || []);
      const keep = (el) => {
        if (!changed.some(([seen]) => seen === el)) changed.push([el, el.getAttribute("style")]);
      };
      const LIBRARY = ".swiper-initialized, .swiper-container-initialized, .slick-initialized, .splide.is-initialized, .flickity-enabled, .owl-loaded, .carousel";
      const groups = new Map();
      const add = (el) => {
        const parent = el.parentElement;
        if (!parent || el.closest(LIBRARY)) return;
        if (!groups.has(parent)) groups.set(parent, []);
        if (!groups.get(parent).includes(el)) groups.get(parent).push(el);
      };
      document.querySelectorAll('[aria-roledescription="slide"], .slide').forEach(add);
      document.querySelectorAll("body *").forEach((el) => {
        const cls = typeof el.className === "string" ? el.className : "";
        if (/(^|[\s_-])(track|slides)($|[\s])/i.test(cls) && el.children.length > 1) [...el.children].forEach(add);
      });

      const visible = (el) => {
        const st = getComputedStyle(el);
        return st.display !== "none" && st.visibility !== "hidden" && Number(st.opacity) > 0;
      };
      const overlaps = (a, b) => a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;

      for (const [track, slides] of groups) {
        if (slides.length < 2) continue;
        const [first, ...others] = slides;
        const t = getComputedStyle(track).transform;
        if (t && t !== "none") {
          keep(track);
          track.style.setProperty("transform", "none", "important");
        }
        const st = getComputedStyle(first);
        if (!visible(first) || Number(st.opacity) < 1) {
          keep(first);
          if (st.display === "none") first.style.setProperty("display", "block", "important");
          first.style.setProperty("visibility", "visible", "important");
          first.style.setProperty("opacity", "1", "important");
        }
        const at = first.getBoundingClientRect();
        for (const other of others) {
          if (!visible(other) || !overlaps(at, other.getBoundingClientRect())) continue;
          keep(other);
          other.style.setProperty("visibility", "hidden", "important");
        }
      }
    })
    .catch(() => null);
}

// A page that scrolls an inner element instead of the document (a fixed-height
// body with an `overflow: auto` wrapper) is one screen tall to a full-page
// screenshot. The tallest such element and the document are let grow to
// their content, unclipped.
async function unclipScroller(page) {
  await page
    .evaluate(() => {
      const scrolls = (el) => {
        const { overflowY } = getComputedStyle(el);
        return /(auto|scroll|overlay)/.test(overflowY) && el.scrollHeight > el.clientHeight + 1;
      };
      let scroller = null;
      for (const el of document.querySelectorAll("body *")) {
        if (el.clientHeight < window.innerHeight / 2 || !scrolls(el)) continue;
        if (!scroller || el.scrollHeight > scroller.scrollHeight) scroller = el;
      }
      const changed = (window.__lagrangeUnclipped = window.__lagrangeUnclipped || []);
      const loosen = (el) => {
        if (changed.some(([seen]) => seen === el)) return;
        changed.push([el, el.getAttribute("style")]);
        el.style.setProperty("height", "auto", "important");
        el.style.setProperty("max-height", "none", "important");
        el.style.setProperty("overflow", "visible", "important");
      };
      if (scroller) {
        for (let el = scroller; el && el !== document.documentElement; el = el.parentElement) loosen(el);
      }
      loosen(document.documentElement);
      if (document.body) loosen(document.body);
    })
    .catch(() => null);
}

// A smooth-scroll library (Locomotive, Lenis in transform mode, ASScroll)
// keeps the document one screen tall and moves a wrapper with a translate.
// That wrapper, taller than the screen and clipped by an ancestor or a
// root no taller than the screen, loses its transform and grows to its
// content, with its ancestors (`design/FR-292/S1`).
async function unrollTransform(page) {
  return page
    .evaluate(() => {
      const root = document.documentElement;
      const translate = (el) => {
        const t = getComputedStyle(el).transform;
        if (!t || t === "none") return false;
        const m = /^matrix\(([^)]+)\)$/.exec(t);
        if (!m) return false;
        const [a, b, c, d] = m[1].split(",").map(Number);
        return a === 1 && b === 0 && c === 0 && d === 1;
      };
      const clips = (el) => {
        if (root.scrollHeight <= window.innerHeight + 1) return true;
        for (let at = el.parentElement; at && at !== root; at = at.parentElement) {
          if (/hidden|clip/.test(getComputedStyle(at).overflowY)) return true;
        }
        return false;
      };
      let wrapper = null;
      for (const el of document.querySelectorAll("body *")) {
        const tall = Math.max(el.scrollHeight, el.getBoundingClientRect().height);
        if (tall <= window.innerHeight + 1 || !translate(el) || !clips(el)) continue;
        if (!wrapper || tall > Math.max(wrapper.scrollHeight, wrapper.getBoundingClientRect().height)) wrapper = el;
      }
      if (!wrapper) return false;
      const changed = (window.__lagrangeUnclipped = window.__lagrangeUnclipped || []);
      const loosen = (el) => {
        if (changed.some(([seen]) => seen === el)) return;
        changed.push([el, el.getAttribute("style")]);
        el.style.setProperty("height", "auto", "important");
        el.style.setProperty("max-height", "none", "important");
        el.style.setProperty("overflow", "visible", "important");
      };
      // A fixed or absolute frame takes no room in the document: each one
      // from the wrapper up is put back in its flow.
      for (let el = wrapper; el && el !== root; el = el.parentElement) {
        loosen(el);
        if (/fixed|absolute/.test(getComputedStyle(el).position)) {
          el.style.setProperty("position", "relative", "important");
          el.style.setProperty("inset", "auto", "important");
        }
      }
      loosen(root);
      wrapper.style.setProperty("transform", "none", "important");
      return true;
    })
    .catch(() => false);
}

// True when most of what lies below the first screen is invisible (opacity
// 0 or `visibility: hidden`, on itself or an ancestor): a pager's other
// screens, waiting to be made active.
async function belowFirstScreenHidden(page) {
  return page
    .evaluate(() => {
      let shown = 0;
      let hidden = 0;
      for (const el of document.querySelectorAll("body *")) {
        const box = el.getBoundingClientRect();
        if (box.top < window.innerHeight || box.width === 0 || box.height === 0) continue;
        if (el.children.length > 0 && !el.querySelector("img,svg,video,canvas")) continue;
        if (el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) shown++;
        else hidden++;
      }
      return hidden > 0 && hidden > shown;
    })
    .catch(() => false);
}

// Each changed element's style attribute put back, latest change first, so
// an element changed twice ends as it began.
async function undo(page, keys) {
  await page
    .evaluate((keys) => {
      for (const key of keys) {
        for (const [el, style] of (window[key] || []).reverse()) {
          if (style === null) el.removeAttribute("style");
          else el.setAttribute("style", style);
        }
        window[key] = [];
      }
    }, keys)
    .catch(() => null);
}

// Every change undone and the hold style removed.
async function restore(page) {
  await undo(page, ["__lagrangeHidden", "__lagrangeUnclipped", "__lagrangeSliders"]);
  await page
    .evaluate(() => document.querySelectorAll("style[data-axonn-hold]").forEach((el) => el.remove()))
    .catch(() => null);
}

// A page that shows one screen at a time and moves on wheel events (or
// PageDown): stepped screen by screen, the page's clock run for each step,
// each screen's facts read and then shot, until a screen repeats or
// `MAX_SCREENS`. Two screens are one when under 1% of their pixels differ
// (`sameScreen`), so a moving background does not make every screen new.
// The screens are stacked into one picture and their facts into one record,
// `y` offset by each screen's place. Fixed and sticky elements are hidden
// from the second screen on, so a header shows once (`design/FR-292/S2`);
// one taller than half the screen is a panel and stays. Each screen is a
// section. Answers null for a page that is not one screen tall or does not
// move, and leaves the page on its first screen.
async function stepScreens(page, width) {
  const tall = await page.evaluate(() => document.documentElement.scrollHeight).catch(() => Infinity);
  if (tall > HEIGHT + 1) return null;

  const shot = async () => PNG.sync.read(await page.screenshot({ animations: "disabled", caret: "hide" }));
  const firstFacts = await screenFacts(page);
  const first = await shot();

  let how = "wheel";
  const step = async (by = 1) => {
    if (how === "wheel") {
      await page.mouse.move(width / 2, HEIGHT / 2);
      await page.mouse.wheel(0, by * HEIGHT);
    } else {
      await page.keyboard.press(by > 0 ? "PageDown" : "PageUp");
    }
    // ⚠️ A wheel event reaches the page's handler after `wheel` returns;
    // its own timers only start once it has, so they are run after it.
    await page.waitForTimeout(INPUT_MS);
    await page.clock.runFor(SCREEN_MS).catch(() => page.waitForTimeout(SCREEN_MS));
    await finishAnimations(page);
  };

  await step();
  let next = await shot();
  if (sameScreen(next, first)) {
    how = "key";
    await step();
    next = await shot();
    if (sameScreen(next, first)) return null;
  }

  // The second screen is read and shot again with fixed elements hidden.
  await hideFixed(page);
  const screens = [first];
  const facts = [firstFacts];
  let currentFacts = await screenFacts(page);
  let current = await shot();
  // A screen seen before is stepped from once more before the pager counts
  // as ended: the step may have landed while the page still ignored input.
  let again = false;
  while (screens.length < MAX_SCREENS) {
    const seen = screens.some((screen) => sameScreen(screen, current));
    if (seen && again) break;
    if (!seen) {
      screens.push(current);
      facts.push(currentFacts);
    }
    again = seen;
    await step();
    currentFacts = await screenFacts(page);
    current = await shot();
  }

  // Back to the first screen for the next width.
  for (let n = 0; n < screens.length + 1; n++) await step(-1);

  return { png: stack(screens), facts: stackFacts(facts, width) };
}

// The facts of what the screen shows: elements outside the viewport and
// those hidden (the other panels, the fixed header from the second screen
// on) are left out.
async function screenFacts(page) {
  const facts = await page.evaluate(collectFacts, MAX_ELEMENTS).catch(() => null);
  if (!facts) return null;
  const shown = new Set(facts.elements.filter((e) => !e.hid && e.y < HEIGHT && e.y + e.h > 0).map((e) => e.i));
  const name = await page.evaluate(screenName).catch(() => null);
  return { ...facts, name, elements: facts.elements.filter((e) => shown.has(e.i)) };
}

// The screen's first shown `h1`-`h3` outside navigation, as `collectFacts`
// names a section; null when it has none.
function screenName() {
  for (const h of document.querySelectorAll("h1,h2,h3")) {
    if (h.closest("nav,aside,[role=navigation]")) continue;
    const box = h.getBoundingClientRect();
    if (box.height === 0 || box.bottom <= 0 || box.top >= window.innerHeight) continue;
    if (!h.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
    const text = h.textContent.replace(/\s+/g, " ").trim();
    if (text) return text.slice(0, 60);
  }
  return null;
}

function stackFacts(screens, width) {
  const elements = [];
  const sections = [];
  screens.forEach((facts, k) => {
    if (!facts) return;
    const offset = k * HEIGHT;
    const base = elements.length;
    const index = new Map(facts.elements.map((e, n) => [e.i, base + n]));
    sections.push({ i: k, name: facts.name || `screen ${k + 1}`, y: offset, h: HEIGHT, path: [] });
    for (const e of facts.elements) {
      if (elements.length >= MAX_ELEMENTS) break;
      elements.push({ ...e, i: index.get(e.i), parent: index.get(e.parent) ?? null, section: k, y: e.y + offset });
    }
  });
  return {
    width,
    height: screens.length * HEIGHT,
    truncated: elements.length >= MAX_ELEMENTS,
    sections,
    elements,
  };
}

function stack(pngs) {
  const width = pngs[0].width;
  const out = new PNG({ width, height: pngs.reduce((sum, p) => sum + p.height, 0) });
  let top = 0;
  for (const p of pngs) {
    for (let y = 0; y < p.height; y++) {
      p.data.copy(out.data, (top + y) * width * 4, y * p.width * 4, y * p.width * 4 + Math.min(width, p.width) * 4);
    }
    top += p.height;
  }
  return out;
}

async function hideFixed(page) {
  await page
    .evaluate(() => {
      const hidden = (window.__lagrangeHidden = window.__lagrangeHidden || []);
      for (const el of document.querySelectorAll("body *")) {
        // A screen-sized fixed element is a panel, not a bar.
        if (!/fixed|sticky/.test(getComputedStyle(el).position)) continue;
        if (el.getBoundingClientRect().height > window.innerHeight / 2) continue;
        hidden.push([el, el.getAttribute("style")]);
        el.style.setProperty("visibility", "hidden", "important");
      }
    })
    .catch(() => null);
}
