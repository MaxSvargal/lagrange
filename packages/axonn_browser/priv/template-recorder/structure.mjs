// What a page is made of (`make-capture-refinement-fast-and-stable`,
// `make-capture-fixes-converge` D1, `design/FR-279`..`FR-281`, `FR-289`).
//
// Pure: no imports, no I/O. `shoot.mjs` and `compare.mjs` import it, and
// `node --test structure.test.mjs` runs it without the image's packages.
//
//   * `collectFacts(limit)` runs IN THE PAGE (`page.evaluate(collectFacts, n)`):
//     the elements' geometry, computed styles (colours as `#rrggbb` or
//     `#rrggbb/a.aa`, a radius as drawn) and nesting, those a visitor cannot
//     see marked `hid`, those hidden from assistive tech `ah`, each one's
//     stacking `layer`, and the page's sections, bounded. It must stay
//     self-contained, since Playwright sends its source text.
//     `Axonn.Design.Capture.Causes` matches two pages' facts and names their
//     differences.
//   * `alignedDiff(source, rendered, options)` compares two RGBA images band
//     by band, each band at the vertical offset that fits it best within
//     `SEARCH_ROWS`, with masked regions left out; `cropMismatch` and
//     `sameScreen` reuse it for a crop pair and a pager's screens.
//   * `sectionCrops(sourceFacts, renderedFacts)` plans each section's paired
//     crops, cut with `cropRows` in pieces of at most `CROP_ROWS` rows.
//   * `shotPair(source, rendered, sourceFacts, renderedFacts, options)`
//     reads both screenshots at the width they were shot at, gives their
//     first `rows` rows to compare and cuts each crop from the whole.
//   * `contentHeight()` (IN THE PAGE) and `coverageShare` measure how much
//     of a page a screenshot covers.

export const MAX_ELEMENTS = 1500;
export const CROP_ROWS = 1000;

// --- facts, in the page ----------------------------------------------------

export function collectFacts(limit) {
  const SKIP = new Set(["SCRIPT", "STYLE", "NOSCRIPT", "TEMPLATE", "HEAD", "META", "LINK", "TITLE", "BR"]);
  const MEDIA = new Set(["IMG", "svg", "SVG", "VIDEO", "CANVAS", "IFRAME", "PICTURE", "INPUT", "BUTTON", "SELECT", "TEXTAREA"]);
  const MASKED = new Set(["CANVAS", "IFRAME", "VIDEO", "LOTTIE-PLAYER", "DOTLOTTIE-PLAYER", "MODEL-VIEWER"]);
  const MASK_NAME = /(^|[\s_-])(y?maps?|map-container|lottie|three|webgl)([\s_-]|$)/i;

  // A colour as `#rrggbb`, or `#rrggbb/a.aa` under full opacity, or null
  // when fully transparent. A value that is not `rgb()` (`oklab()`,
  // `oklch()`, `lab()`, `color()`) is painted opaque on a 1x1 canvas and
  // read back, its alpha taken from the value (`design/FR-289/S5`).
  let canvas = null;
  const painted = (value) => {
    try {
      if (!canvas) {
        const el = document.createElement("canvas");
        el.width = 1;
        el.height = 1;
        canvas = el.getContext("2d", { willReadFrequently: true });
      }
      const a = /\/\s*([\d.]+)(%?)\s*\)\s*$/.exec(value);
      const alpha = a ? Number(a[1]) / (a[2] ? 100 : 1) : 1;
      const opaque = a ? value.slice(0, a.index).trimEnd() + ")" : value;
      canvas.clearRect(0, 0, 1, 1);
      canvas.fillStyle = "#000";
      canvas.fillStyle = opaque;
      canvas.fillRect(0, 0, 1, 1);
      const [r, g, b] = canvas.getImageData(0, 0, 1, 1).data;
      return [r, g, b, alpha];
    } catch {
      return null;
    }
  };
  const hex = (value) => {
    if (!value) return value;
    const m = /^rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)$/.exec(value);
    const rgba = m ? [m[1], m[2], m[3], m[4] ?? 1].map(Number) : value === "transparent" ? [0, 0, 0, 0] : painted(value);
    if (!rgba) return value;
    const [r, g, b, alpha] = rgba;
    if (alpha === 0) return null;
    const h = [r, g, b].map((n) => Math.round(n).toString(16).padStart(2, "0")).join("");
    return alpha < 1 ? `#${h}/${alpha.toFixed(2)}` : `#${h}`;
  };
  const sides = (s, prop) => {
    const v = ["top", "right", "bottom", "left"].map((side) => s.getPropertyValue(`${prop}-${side}`));
    if (v.every((x) => x === "0px")) return null;
    if (v.every((x) => x === v[0])) return v[0];
    if (v[0] === v[2] && v[1] === v[3]) return `${v[0]} ${v[1]}`;
    return v.join(" ");
  };
  const ownText = (el) => {
    let text = "";
    for (const node of el.childNodes) if (node.nodeType === 3) text += node.textContent;
    return text.replace(/\s+/g, " ").trim().slice(0, 80);
  };
  const sx = window.scrollX;
  const sy = window.scrollY;
  const elements = [];
  let truncated = false;

  // The content root (`design/FR-289/S7`): from `body`, past fixed and
  // absolutely positioned children, dialogs and what a visitor cannot see,
  // into the in-flow child holding at least 80% of the page's height (or
  // the only one), repeatedly. Its in-flow children taller than 40 px are
  // the sections, with any in-flow sibling passed on the way that lies
  // wholly above or below it (a header, a footer) but not one beside it
  // (a sidebar).
  const PATH_SKIP = new Set(["SCRIPT", "STYLE", "NOSCRIPT", "TEMPLATE", "LINK", "META"]);
  const shown = (el) => {
    if (SKIP.has(el.tagName)) return false;
    const st = getComputedStyle(el);
    if (st.display === "none" || st.visibility === "hidden" || Number(st.opacity) === 0) return false;
    const r = el.getBoundingClientRect();
    return r.width >= 2 && r.height >= 2;
  };
  const dialog = (el) =>
    el.tagName === "DIALOG" ||
    /^(dialog|alertdialog)$/.test(el.getAttribute("role") || "") ||
    el.getAttribute("aria-modal") === "true";
  const inFlow = (el) => shown(el) && !dialog(el) && !/^(fixed|absolute)$/.test(getComputedStyle(el).position);
  const tallOf = (el) => el.getBoundingClientRect().height;
  const blocks = (el) => [...el.children].filter((c) => inFlow(c) && tallOf(c) > 40);
  const body = document.body || document.documentElement;
  const pageHeight = Math.max(document.documentElement.scrollHeight || 0, body.scrollHeight || 0, 1);
  let root = body;
  const beside = [];
  const area = (el) => {
    const r = el.getBoundingClientRect();
    return r.width * r.height;
  };
  for (;;) {
    const kids = [...root.children].filter(inFlow);
    // Of several that tall (a sidebar beside the content), the largest
    // that is not navigation.
    const big =
      kids.length === 1
        ? kids[0]
        : kids
            .filter((k) => tallOf(k) >= 0.8 * pageHeight && !k.matches("nav,aside,[role=navigation]"))
            .sort((p, q) => area(q) - area(p))[0];
    if (!big || !blocks(big).length) break;
    const b = big.getBoundingClientRect();
    for (const k of kids) {
      if (k === big) continue;
      const r = k.getBoundingClientRect();
      if (r.height > 40 && (r.bottom <= b.top + 1 || r.top >= b.bottom - 1)) beside.push(k);
    }
    root = big;
  }
  const pathOf = (el) => {
    const path = [];
    for (let at = el; at && at !== body; at = at.parentElement) {
      const parent = at.parentElement;
      if (!parent) break;
      path.unshift([...parent.children].filter((c) => !PATH_SKIP.has(c.tagName)).indexOf(at));
    }
    return path;
  };
  const LANDMARKS = { HEADER: "banner", NAV: "navigation", MAIN: "main", FOOTER: "contentinfo", ASIDE: "complementary", FORM: "form" };
  // Named by its first shown `h1`-`h3` outside navigation, else by its
  // landmark, id or class.
  const OUTSIDE = "nav,aside,[role=navigation]";
  const nameOf = (el) => {
    const headings = el.matches("h1,h2,h3") ? [el] : [...el.querySelectorAll("h1,h2,h3")];
    const heading = headings.find((h) => !h.closest(OUTSIDE) && shown(h) && h.textContent.trim());
    const text = heading && heading.textContent.replace(/\s+/g, " ").trim().slice(0, 60);
    if (text) return text;
    const role = el.getAttribute("role") || LANDMARKS[el.tagName];
    if (role) return role;
    const tag = el.tagName.toLowerCase();
    if (el.id) return `${tag}#${el.id}`;
    const cls = typeof el.className === "string" ? el.className.trim().split(/\s+/)[0] : "";
    return cls ? `${tag}.${cls}` : tag;
  };
  const sectionEls = [...beside, ...blocks(root)].sort(
    (p, q) => p.getBoundingClientRect().top - q.getBoundingClientRect().top,
  );
  const sections = sectionEls.map((el, i) => {
    const r = el.getBoundingClientRect();
    return { i, name: nameOf(el), y: Math.round(r.top + sy), h: Math.round(r.height), path: pathOf(el) };
  });
  const sectionOf = (el) => {
    for (let at = el; at; at = at.parentElement) {
      const n = sectionEls.indexOf(at);
      if (n >= 0) return n;
    }
    return null;
  };

  // Recorded elements by node, for each one's nearest recorded ancestor.
  const indexOf = new Map();
  const parentOf = (el) => {
    for (let at = el.parentElement; at; at = at.parentElement) {
      if (indexOf.has(at)) return indexOf.get(at);
    }
    return null;
  };
  // Wholly outside an ancestor that hides its overflow: a carousel's other
  // slides. Measured as the page is shot, after `capture.mjs` let any
  // scroller grow, so only clipping the page keeps counts.
  const clipped = (el, rect) => {
    for (let at = el.parentElement; at && at !== document.documentElement; at = at.parentElement) {
      const st = getComputedStyle(at);
      if (!/hidden|clip/.test(st.overflowX + st.overflowY)) continue;
      const a = at.getBoundingClientRect();
      if (rect.right <= a.left || rect.left >= a.right || rect.bottom <= a.top || rect.top >= a.bottom) return true;
    }
    return false;
  };

  // The stacking layer an element paints in, for telling an overlap meant
  // as design from an accident (`design/FR-424`): its nearest self-or-
  // ancestor that is fixed or sticky, or sets a `z-index` on a positioned
  // element or a flex or grid item; 0, the page, when none does. Plain
  // `position: absolute` declares no layer.
  const layers = new Map();
  let lastLayer = 0;
  const layerOf = (el) => {
    if (!el || el === document.documentElement) return 0;
    if (layers.has(el)) return layers.get(el);
    const st = getComputedStyle(el);
    const parent = el.parentElement;
    const item = Boolean(parent) && /flex|grid/.test(getComputedStyle(parent).display);
    const z = st.zIndex && st.zIndex !== "auto";
    const declares = /^(fixed|sticky)$/.test(st.position) || (z && (st.position !== "static" || item));
    const layer = declares ? ++lastLayer : layerOf(parent);
    layers.set(el, layer);
    return layer;
  };

  let transparent = null;
  // The `position: fixed` element being walked, whose subtree a full-page
  // shot draws wherever the viewport stood (`design/FR-379`).
  let pinned = null;
  const walker = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_ELEMENT);
  for (let el = walker.currentNode; el; el = walker.nextNode()) {
    if (SKIP.has(el.tagName)) continue;
    const inSvg = el.ownerSVGElement;
    if (inSvg) continue;
    // What a visitor cannot see, because it or an ancestor has opacity 0
    // (opacity is not inherited, so the ancestor is remembered) or it is
    // `visibility: hidden` (inherited, so its own computed value tells), is
    // recorded with `hid` and its box (`design/FR-289/S8`): a slider's
    // other slides, a pager's other panels.
    if (transparent && !transparent.contains(el)) transparent = null;
    const s = getComputedStyle(el);
    if (s.display === "none") continue;
    if (!transparent && Number(s.opacity) === 0) transparent = el;
    if (pinned && !pinned.contains(el)) pinned = null;
    if (!pinned && s.position === "fixed") pinned = el;
    const hid = Boolean(transparent) || s.visibility === "hidden";
    const rect = el.getBoundingClientRect();
    if (rect.width < 2 || rect.height < 2) continue;

    const text = ownText(el);
    const media = MEDIA.has(el.tagName);
    const bg = hex(s.backgroundColor);
    const border = s.borderTopStyle !== "none" && parseFloat(s.borderTopWidth) > 0;
    const box = bg || s.backgroundImage !== "none" || border;
    if (!text && !media && !box) continue;

    if (elements.length >= limit) {
      truncated = true;
      break;
    }

    const kind = text ? "t" : media ? "m" : "b";
    const fact = {
      i: elements.length,
      parent: parentOf(el),
      section: sectionOf(el),
      tag: el.tagName.toLowerCase(),
      k: kind,
      x: Math.round(rect.left + sx),
      y: Math.round(rect.top + sy),
      w: Math.round(rect.width),
      h: Math.round(rect.height),
      s: {},
    };
    if (text) fact.text = text;
    if (hid) fact.hid = true;
    if (pinned) fact.fix = true;
    if (clipped(el, rect)) fact.clip = true;
    const layer = layerOf(el);
    if (layer) fact.layer = layer;
    if (el.closest("[aria-hidden=true]")) fact.ah = true;
    const alt = el.getAttribute("alt") || el.getAttribute("aria-label");
    if (alt) fact.alt = alt.slice(0, 80);
    const cls = typeof el.className === "string" ? el.className : "";
    if (MASKED.has(el.tagName.toUpperCase()) || MASK_NAME.test(cls) || MASK_NAME.test(el.id || "")) fact.mask = true;

    const st = fact.s;
    if (text) {
      st.ff = s.fontFamily.split(",")[0].replace(/["']/g, "").trim();
      st.fs = s.fontSize;
      st.fw = s.fontWeight;
      st.lh = s.lineHeight;
      if (s.letterSpacing !== "normal") st.ls = s.letterSpacing;
      st.c = hex(s.color);
      if (s.textTransform !== "none") st.tt = s.textTransform;
      if (s.textAlign !== "start" && s.textAlign !== "left") st.ta = s.textAlign;
    }
    if (bg) st.bg = bg;
    if (s.backgroundImage !== "none") st.bgi = s.backgroundImage.startsWith("url") ? "image" : "gradient";
    const p = sides(s, "padding");
    if (p) st.p = p;
    const m = sides(s, "margin");
    if (m) st.m = m;
    if (border) st.b = `${s.borderTopWidth} ${s.borderTopStyle} ${hex(s.borderTopColor)}`;
    // A radius as drawn: never more than half the box's shorter side, so
    // `9999px` on a 40 px button reads 20px (`design/FR-289/S5`).
    const radius = parseFloat(s.borderTopLeftRadius) || 0;
    if (radius > 0) {
      const half = Math.min(rect.width, rect.height) / 2;
      const px = /%/.test(s.borderTopLeftRadius) ? (radius / 100) * rect.width : radius;
      st.r = `${Math.round(Math.min(px, half) * 100) / 100}px`;
    }
    if (s.display !== "block" && s.display !== "inline") st.d = s.display;
    if (s.display.includes("flex") || s.display.includes("grid")) {
      if (s.gap && s.gap !== "normal") st.gap = s.gap;
      if (s.display.includes("flex") && s.flexDirection !== "row") st.dir = s.flexDirection;
      if (s.display.includes("grid") && s.gridTemplateColumns !== "none") {
        st.cols = s.gridTemplateColumns.split(" ").length;
      }
    }
    indexOf.set(el, fact.i);
    elements.push(fact);
  }

  return {
    width: window.innerWidth,
    height: Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0),
    truncated,
    sections,
    elements,
  };
}

// --- pixels ------------------------------------------------------------------

const SIGNATURE_COLUMNS = 24;
// How far a band is looked for from where the band above it was found
// (`design/FR-283`, design.md D6): a few rows of drift are forgiven, a
// section 150 px lower than its source costs its pixels, as a visitor sees.
export const SEARCH_ROWS = 60;
// Two screens of a pager differing in fewer than this share of their pixels
// are one screen (a moving background does not make a screen new).
export const SAME_SCREEN = 0.01;

// Per row, the mean luminance of each of `SIGNATURE_COLUMNS` columns.
export function rowSignatures(img) {
  const cols = SIGNATURE_COLUMNS;
  const out = new Float32Array(img.height * cols);
  const span = img.width / cols;
  for (let y = 0; y < img.height; y++) {
    for (let c = 0; c < cols; c++) {
      const from = Math.floor(c * span);
      const to = Math.max(from + 1, Math.floor((c + 1) * span));
      let sum = 0;
      let n = 0;
      for (let x = from; x < to; x += 2) {
        const i = (y * img.width + x) * 4;
        sum += 0.299 * img.data[i] + 0.587 * img.data[i + 1] + 0.114 * img.data[i + 2];
        n++;
      }
      out[y * cols + c] = n ? sum / n : 255;
    }
  }
  return out;
}

function bandCost(src, ren, renHeight, y0, y1, offset) {
  const cols = SIGNATURE_COLUMNS;
  let cost = 0;
  let n = 0;
  for (let y = y0; y < y1; y += 2) {
    const ry = y + offset;
    if (ry < 0 || ry >= renHeight) {
      cost += 255 * cols;
    } else {
      for (let c = 0; c < cols; c++) cost += Math.abs(src[y * cols + c] - ren[ry * cols + c]);
    }
    n += cols;
  }
  return n ? cost / n : 0;
}

function flat(src, y0, y1) {
  const cols = SIGNATURE_COLUMNS;
  let min = Infinity;
  let max = -Infinity;
  for (let i = y0 * cols; i < y1 * cols; i++) {
    if (src[i] < min) min = src[i];
    if (src[i] > max) max = src[i];
  }
  return max - min < 6;
}

// For each `band`-row band of the source, the offset to add to its rows to
// find them in the rendering.
export function alignBands(source, rendered, { band = 120, search = SEARCH_ROWS } = {}) {
  const src = rowSignatures(source);
  const ren = rowSignatures(rendered);
  const offsets = [];
  let previous = 0;
  for (let y0 = 0; y0 < source.height; y0 += band) {
    const y1 = Math.min(source.height, y0 + band);
    if (flat(src, y0, y1)) {
      offsets.push(previous);
      continue;
    }
    let best = previous;
    let bestCost = bandCost(src, ren, rendered.height, y0, y1, previous);
    for (let o = previous - search; o <= previous + search; o += 4) {
      const cost = bandCost(src, ren, rendered.height, y0, y1, o);
      if (cost < bestCost - 0.01) {
        best = o;
        bestCost = cost;
      }
    }
    for (let o = best - 3; o <= best + 3; o++) {
      const cost = bandCost(src, ren, rendered.height, y0, y1, o);
      if (cost < bestCost - 0.01) {
        best = o;
        bestCost = cost;
      }
    }
    offsets.push(best);
    previous = best;
  }
  return offsets;
}

const inside = (rects, x, y) => {
  for (const r of rects) if (x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h) return true;
  return false;
};

// Rectangles of `facts` elements to leave out of the pixel difference.
export const masksOf = (facts) =>
  (facts?.elements || []).filter((f) => f.mask).map(({ x, y, w, h }) => ({ x, y, w, h }));

// Source and rendering compared band by band. Answers the differing and
// compared pixel counts, the masked share, each source row's differing
// count, the band offsets, and the diff image (`diff`, RGBA of the source's
// size) when `image: true`.
export function alignedDiff(source, rendered, { band = 120, search = SEARCH_ROWS, threshold = 32, sourceMasks = [], renderedMasks = [], image = true } = {}) {
  const offsets = alignBands(source, rendered, { band, search });
  const rows = new Uint32Array(source.height);
  const diff = image ? new Uint8Array(source.width * source.height * 4) : null;
  let differing = 0;
  let compared = 0;
  let masked = 0;

  for (let y = 0; y < source.height; y++) {
    const offset = offsets[Math.floor(y / band)];
    const ry = y + offset;
    const rowMasks = sourceMasks.filter((r) => y >= r.y && y < r.y + r.h);
    const renMasks = renderedMasks.filter((r) => ry >= r.y && ry < r.y + r.h);
    for (let x = 0; x < source.width; x++) {
      const i = (y * source.width + x) * 4;
      if ((rowMasks.length && inside(rowMasks, x, y)) || (renMasks.length && inside(renMasks, x, ry))) {
        masked++;
        if (diff) {
          diff[i] = 200;
          diff[i + 1] = 220;
          diff[i + 2] = 255;
          diff[i + 3] = 255;
        }
        continue;
      }
      compared++;
      let differs;
      if (ry < 0 || ry >= rendered.height || x >= rendered.width) {
        differs = true;
      } else {
        const j = (ry * rendered.width + x) * 4;
        differs =
          Math.abs(source.data[i] - rendered.data[j]) > threshold ||
          Math.abs(source.data[i + 1] - rendered.data[j + 1]) > threshold ||
          Math.abs(source.data[i + 2] - rendered.data[j + 2]) > threshold;
      }
      if (differs) {
        differing++;
        rows[y]++;
      }
      if (diff) {
        if (differs) {
          diff[i] = 255;
          diff[i + 1] = 0;
          diff[i + 2] = 0;
        } else {
          const lum = 0.299 * source.data[i] + 0.587 * source.data[i + 1] + 0.114 * source.data[i + 2];
          const faded = Math.round(178 + lum * 0.3);
          diff[i] = faded;
          diff[i + 1] = faded;
          diff[i + 2] = faded;
        }
        diff[i + 3] = 255;
      }
    }
  }

  const total = source.width * source.height;
  return {
    differing,
    compared,
    mismatch: compared ? differing / compared : 0,
    masked: total ? masked / total : 0,
    offsets,
    rows,
    diff,
  };
}

// Whether two viewport screenshots of a pager show one screen: under
// `SAME_SCREEN` of their pixels differ, compared in place (no band is
// moved: a pager's screen shifted by a few rows is a new screen). A pixel
// differs past 8 in a channel, finer than `alignedDiff`'s 32: two pastel
// panels (#eeffdd and #ffffdd) are two screens, a moving corner is not.
export function sameScreen(a, b, { threshold = 8 } = {}) {
  if (a.width !== b.width || a.height !== b.height) return false;
  let differing = 0;
  for (let i = 0; i < a.data.length; i += 4) {
    if (
      Math.abs(a.data[i] - b.data[i]) > threshold ||
      Math.abs(a.data[i + 1] - b.data[i + 1]) > threshold ||
      Math.abs(a.data[i + 2] - b.data[i + 2]) > threshold
    )
      differing++;
  }
  return differing / (a.width * a.height) < SAME_SCREEN;
}

// A pair of crops' pixel mismatch (`crops.json`, design.md D2): the
// aligned difference of the two pieces, each side's masks moved into the
// piece's rows.
export function cropMismatch(sourcePiece, renderedPiece, { sourceY = 0, renderedY = 0, sourceMasks = [], renderedMasks = [] } = {}) {
  const shift = (masks, y) => masks.map((m) => ({ ...m, y: m.y - y }));
  return alignedDiff(sourcePiece, renderedPiece, {
    image: false,
    sourceMasks: shift(sourceMasks, sourceY),
    renderedMasks: shift(renderedMasks, renderedY),
  }).mismatch;
}

// --- coverage ----------------------------------------------------------------

// Under this share of the page's content shown, a width's coverage is
// recorded; at or above it the screenshot counts as whole (`design/FR-292`).
export const COVERED = 0.95;

// IN THE PAGE: the page's content height. The document's, or an element's
// at least half the screen tall that still scrolls its overflow; an element
// that clips its overflow (a carousel, a masked block) shows what a
// visitor sees and does not count.
export function contentHeight() {
  let tallest = document.documentElement.scrollHeight;
  for (const el of document.querySelectorAll("body *")) {
    if (el.clientHeight < window.innerHeight / 2) continue;
    if (!/(auto|scroll|overlay)/.test(getComputedStyle(el).overflowY)) continue;
    if (el.scrollHeight <= el.clientHeight + 1) continue;
    tallest = Math.max(tallest, el.scrollHeight);
  }
  return tallest;
}

// The share a screenshot `shot` rows tall shows of `content` rows, or null
// when it counts as whole.
export function coverageShare(shot, content) {
  if (!(content > 0)) return null;
  const share = shot / content;
  return share < COVERED ? Number(share.toFixed(3)) : null;
}

// Rows `y`..`y + height` of an RGBA image, clamped to it, padded white.
export function cropRows(img, y, height) {
  const out = new Uint8Array(img.width * height * 4).fill(255);
  for (let row = 0; row < height; row++) {
    const from = y + row;
    if (from < 0 || from >= img.height) continue;
    out.set(img.data.subarray(from * img.width * 4, (from + 1) * img.width * 4), row * img.width * 4);
  }
  return { width: img.width, height, data: out };
}

// Where the rendering drew each source section: the one of the same name,
// else the one in the same place (as `Capture.Causes` pairs them).
export function matchSections(source, rendered) {
  const theirs = rendered?.sections || [];
  const byName = new Map(theirs.map((s) => [s.name, s]));
  return (source?.sections || []).map((s, n) => [s, byName.get(s.name) ?? theirs[n] ?? null]);
}

// Each section's paired crops: `{section, n, source: {y, height},
// rendered: {y, height}}`, the section cut in pieces of at most `rows`
// rows at full resolution, never scaled. A piece a side has no rows for is
// cut past its end and so padded white by `cropRows`.
export function sectionCrops(sourceFacts, renderedFacts, { rows = CROP_ROWS } = {}) {
  const crops = [];
  for (const [s, r] of matchSections(sourceFacts, renderedFacts)) {
    if (!(s.h > 0)) continue;
    const tall = Math.max(s.h, r?.h ?? 0);
    for (let n = 1, top = 0; top < tall; n++, top += rows) {
      const height = Math.min(rows, tall - top);
      crops.push({
        section: s.i,
        n,
        source: { y: s.y + top, height },
        rendered: { y: (r ? r.y : s.y) + top, height },
      });
    }
  }
  return crops;
}

// The first `width` columns of an RGBA image; the image itself when it is
// no wider.
export function narrow(img, width) {
  if (img.width <= width) return img;
  const out = new Uint8Array(width * img.height * 4);
  for (let row = 0; row < img.height; row++) {
    const from = row * img.width * 4;
    out.set(img.data.subarray(from, from + width * 4), row * width * 4);
  }
  return { width, height: img.height, data: out };
}

const top = (img, rows) =>
  img.height > rows ? { width: img.width, height: rows, data: img.data.subarray(0, img.width * rows * 4) } : img;

// Two screenshots at one width (`design/FR-378`): `source` and `rendered`
// are their first `rows` rows, `crops` is `sectionCrops`'s list, and
// `piece(crop)` cuts a crop's pair from the whole screenshots.
export function shotPair(source, rendered, sourceFacts, renderedFacts, { width, rows, cropRows: tall = CROP_ROWS } = {}) {
  const wholeSource = narrow(source, width);
  const wholeRendered = narrow(rendered, width);
  return {
    source: top(wholeSource, rows),
    rendered: top(wholeRendered, rows),
    crops: sourceFacts ? sectionCrops(sourceFacts, renderedFacts, { rows: tall }) : [],
    piece: (crop) => ({
      source: cropRows(wholeSource, crop.source.y, crop.source.height),
      rendered: cropRows(wholeRendered, crop.rendered.y, crop.rendered.height),
    }),
  };
}
