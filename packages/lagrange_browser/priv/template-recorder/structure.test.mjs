// node --test packages/lagrange_browser/priv/template-recorder/structure.test.mjs
// guards: design/FR-280, design/FR-281, design/FR-282, design/FR-283, design/FR-289, design/FR-292
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  alignedDiff,
  collectFacts,
  contentHeight,
  coverageShare,
  cropMismatch,
  cropRows,
  sameScreen,
  sectionCrops,
} from "./structure.mjs";

// --- a DOM just big enough for `collectFacts` ---------------------------------

const STYLE = {
  display: "block",
  visibility: "visible",
  opacity: "1",
  position: "static",
  backgroundColor: "rgba(0, 0, 0, 0)",
  backgroundImage: "none",
  borderTopStyle: "none",
  borderTopWidth: "0px",
  borderTopColor: "rgb(0, 0, 0)",
  borderTopLeftRadius: "0px",
  fontFamily: "Inter",
  fontSize: "16px",
  fontWeight: "400",
  lineHeight: "24px",
  letterSpacing: "normal",
  color: "rgb(17, 17, 17)",
  textTransform: "none",
  textAlign: "start",
  flexDirection: "row",
  gap: "normal",
  gridTemplateColumns: "none",
  overflowX: "visible",
  overflowY: "visible",
};

// `h(tag, {box: [x, y, w, h], style, text, id, cls, attrs}, ...children)`.
// Selectors: a tag, or `[name=value]`, or a comma-separated list of those.
function h(tag, { box = [0, 0, 0, 0], style = {}, text, id = "", cls = "", attrs = {} } = {}, ...children) {
  const [x, y, w, height] = box;
  const one = (selector) => {
    const attr = /^\[([\w-]+)=([\w-]+)\]$/.exec(selector);
    return attr ? attrs[attr[1]] === attr[2] : selector === tag;
  };
  const descendants = () => children.flatMap((c) => [c, ...c.descendants()]);
  const el = {
    tagName: tag.toUpperCase(),
    id,
    className: cls,
    parentElement: null,
    children,
    childNodes: text ? [{ nodeType: 3, textContent: text }, ...children] : children,
    computed: { ...STYLE, ...style },
    getAttribute: (name) => attrs[name] ?? null,
    getBoundingClientRect: () => ({ left: x, top: y, width: w, height, right: x + w, bottom: y + height }),
    contains(other) {
      for (let at = other; at; at = at.parentElement) if (at === el) return true;
      return false;
    },
    matches: (selector) => selector.split(",").some((s) => one(s.trim())),
    closest(selector) {
      for (let at = el; at; at = at.parentElement) if (at.matches(selector)) return at;
      return null;
    },
    descendants,
    querySelectorAll: (selector) => descendants().filter((d) => d.matches(selector)),
    querySelector: (selector) => descendants().find((d) => d.matches(selector)) ?? null,
    get textContent() {
      return (text ?? "") + children.map((c) => c.textContent).join("");
    },
  };
  for (const child of children) child.parentElement = el;
  return el;
}

// A 1x1 canvas that paints the colours `paints` names, as Chromium would.
const canvasPainting = (paints) => () => {
  let fill = null;
  return {
    getContext: () => ({
      clearRect() {},
      fillRect() {},
      set fillStyle(value) {
        fill = value;
      },
      getImageData: () => ({ data: paints[fill] ?? [0, 0, 0, 255] }),
    }),
  };
};

function install(body, { paints = {} } = {}) {
  const html = h("html", { box: [0, 0, 390, body.getBoundingClientRect().height] }, body);
  html.scrollHeight = body.getBoundingClientRect().height;
  const order = [];
  const walk = (el) => {
    order.push(el);
    el.children.forEach(walk);
  };
  walk(body);
  globalThis.window = { scrollX: 0, scrollY: 0, innerWidth: 390, innerHeight: 900 };
  globalThis.NodeFilter = { SHOW_ELEMENT: 1 };
  globalThis.getComputedStyle = (el) => ({ ...el.computed, getPropertyValue: () => "0px" });
  globalThis.document = {
    body,
    documentElement: html,
    createElement: canvasPainting(paints),
    querySelectorAll: (selector) => (selector === "body *" ? body.descendants() : []),
    createTreeWalker: () => {
      let n = 0;
      return { currentNode: order[0], nextNode: () => order[++n] ?? null };
    },
  };
}

function facts(body, options) {
  install(body, options);
  return collectFacts(1500);
}

const filled = { backgroundColor: "rgb(240, 240, 240)" };
const section = (name, y) =>
  h("section", { box: [0, y, 390, 400], style: filled }, h("h2", { box: [16, y + 40, 358, 40], text: name }));

test("a chain of single children is collapsed to the sections inside it", () => {
  const body = h(
    "body",
    { box: [0, 0, 390, 1200] },
    h("div", { box: [0, 0, 390, 1200], id: "app" },
      h("div", { box: [0, 0, 390, 1200], cls: "wrapper" },
        h("main", { box: [0, 0, 390, 1200] }, section("Alpha", 0), section("Beta", 400), section("Gamma", 800)))),
  );
  const result = facts(body);
  assert.deepEqual(result.sections.map((s) => s.name), ["Alpha", "Beta", "Gamma"]);
  assert.deepEqual(result.sections[1], { i: 1, name: "Beta", y: 400, h: 400, path: [0, 0, 0, 1] });

  const beta = result.elements.find((e) => e.text === "Beta");
  const box = result.elements.find((e) => e.tag === "section" && e.y === 400);
  assert.equal(beta.section, 1);
  assert.equal(beta.parent, box.i);
  assert.equal(result.elements[beta.i], beta);
});

test("a carousel's slide outside its clipping frame is marked clipped", () => {
  const body = h(
    "body",
    { box: [0, 0, 390, 300] },
    h("div", { box: [0, 0, 390, 300], cls: "carousel", style: { overflowX: "hidden" } },
      h("p", { box: [16, 100, 358, 24], text: "First slide" }),
      h("p", { box: [406, 100, 358, 24], text: "Second slide" })),
  );
  const result = facts(body);
  const slide = (text) => result.elements.find((e) => e.text === text);
  assert.equal(slide("First slide").clip, undefined);
  assert.equal(slide("Second slide").clip, true);
});

// design/FR-289/S8: what a visitor cannot see is recorded, marked.
test("an element under a transparent ancestor or hidden is recorded hid, with its box", () => {
  const body = h(
    "body",
    { box: [0, 0, 390, 900] },
    h("section", { box: [0, 0, 390, 900] }, h("h2", { box: [16, 40, 358, 40], text: "Shown" })),
    h("section", { box: [0, 0, 390, 900], style: { opacity: "0" } }, h("h2", { box: [16, 40, 358, 40], text: "Faded" })),
    h("section", { box: [0, 0, 390, 900] }, h("h2", { box: [16, 90, 358, 40], text: "Hidden", style: { visibility: "hidden" } })),
    h("section", { box: [0, 0, 390, 900] }, h("h2", { box: [16, 140, 358, 40], text: "After" })),
  );
  const byText = new Map(facts(body).elements.map((e) => [e.text, e]));
  assert.equal(byText.get("Shown").hid, undefined);
  assert.equal(byText.get("Faded").hid, true);
  assert.deepEqual([byText.get("Faded").y, byText.get("Faded").h], [40, 40]);
  assert.equal(byText.get("Hidden").hid, true);
  assert.equal(byText.get("Hidden").y, 90);
  // The transparent ancestor ends with its subtree.
  assert.equal(byText.get("After").hid, undefined);
});

// design/FR-379
test("an element inside a fixed bar is recorded fix", () => {
  const body = h(
    "body",
    { box: [0, 0, 390, 900] },
    h("header", { box: [0, 0, 390, 60], style: { position: "fixed" } }, h("a", { box: [16, 16, 80, 24], text: "Home" })),
    h("main", { box: [0, 60, 390, 840] }, h("h1", { box: [16, 80, 358, 40], text: "Title" })),
  );
  const byText = new Map(facts(body).elements.map((e) => [e.text, e]));
  assert.equal(byText.get("Home").fix, true);
  assert.equal(byText.get("Title").fix, undefined);
});

// design/FR-289/S7
test("sections skip a fixed button and a dialog, and look into the wrapper past its sidebar", () => {
  const body = h(
    "body",
    { box: [0, 0, 1440, 1880] },
    // Above the wrapper, as a header would be, but fixed: not a section.
    h("button", { box: [1380, 16, 48, 48], text: "Menu", style: { position: "fixed" } }),
    h("dialog", { box: [400, 300, 640, 300], attrs: { open: "" } }, h("h2", { box: [420, 320, 600, 40], text: "Sign up" })),
    h("div", { box: [0, 80, 1440, 1800], cls: "shell", style: { display: "flex" } },
      h("aside", { box: [0, 0, 280, 1800], style: filled }, h("h2", { box: [16, 16, 248, 40], text: "Навигация" })),
      h("main", { box: [280, 0, 1160, 1800] },
        h("section", { box: [280, 0, 1160, 900], style: filled }, h("h1", { box: [320, 80, 800, 60], text: "Hero" })),
        h("section", { box: [280, 900, 1160, 900], style: filled }, h("h2", { box: [320, 960, 800, 40], text: "Services" })))),
  );
  const result = facts(body);
  assert.deepEqual(result.sections.map((s) => s.name), ["Hero", "Services"]);
  assert.equal(result.elements.find((e) => e.text === "Services").section, 1);
});

test("a header and a footer beside the page's main block stay sections; a heading in nav names none", () => {
  const body = h(
    "body",
    { box: [0, 0, 390, 2000] },
    h("header", { box: [0, 0, 390, 80], style: filled }, h("nav", { box: [0, 0, 390, 80] }, h("h2", { box: [0, 0, 100, 30], text: "Menu" }))),
    h("main", { box: [0, 80, 390, 1720] }, section("Alpha", 80), section("Beta", 480)),
    h("footer", { box: [0, 1800, 390, 200], style: filled }, h("p", { box: [16, 1820, 358, 24], text: "(c) 2026" })),
  );
  assert.deepEqual(facts(body).sections.map((s) => s.name), ["banner", "Alpha", "Beta", "contentinfo"]);
});

// design/FR-289/S5
test("a colour in another notation is painted to hex, its alpha kept", () => {
  const body = h(
    "body",
    { box: [0, 0, 390, 400] },
    h("div", { box: [0, 0, 300, 200], style: { backgroundColor: "oklab(0.999994 0.0000455678 0.0000200868 / 0.03)" } }),
    h("p", { box: [0, 200, 300, 24], text: "Lab", style: { color: "lab(50 40 30)" } }),
    h("div", { box: [0, 240, 300, 100], style: { backgroundColor: "rgba(10, 20, 30, 0.5)" } }),
  );
  const paints = { "oklab(0.999994 0.0000455678 0.0000200868)": [255, 255, 255, 255], "lab(50 40 30)": [193, 78, 50, 255] };
  const [card, text, plain] = facts(body, { paints }).elements;
  assert.equal(card.s.bg, "#ffffff/0.03");
  assert.equal(text.s.c, "#c14e32");
  assert.equal(plain.s.bg, "#0a141e/0.50");
});

test("a radius is recorded as drawn: no more than half the box's shorter side", () => {
  const body = h(
    "body",
    { box: [0, 0, 390, 400] },
    h("div", { box: [0, 0, 300, 200], style: { ...filled, borderTopLeftRadius: "3.35544e+07px" } }),
    h("div", { box: [0, 200, 300, 100], style: { ...filled, borderTopLeftRadius: "20px" } }),
    h("div", { box: [0, 300, 40, 40], style: { ...filled, borderTopLeftRadius: "50%" } }),
  );
  assert.deepEqual(facts(body).elements.map((e) => e.s.r), ["100px", "20px", "20px"]);
});

// design/FR-292: coverage counts only scrolling overflow.
test("only an element that scrolls its overflow makes a page partly covered", () => {
  const box = (overflowY) => {
    const el = h("div", { box: [0, 0, 390, 600], style: { overflowY } });
    el.clientHeight = 600;
    el.scrollHeight = 5000;
    return el;
  };
  install(h("body", { box: [0, 0, 390, 2000] }, box("hidden")));
  assert.equal(contentHeight(), 2000);
  assert.equal(coverageShare(2000, contentHeight()), null);

  install(h("body", { box: [0, 0, 390, 2000] }, box("auto")));
  assert.equal(contentHeight(), 5000);
  assert.equal(coverageShare(2000, contentHeight()), 0.4);

  // 95% and over is whole.
  assert.equal(coverageShare(960, 1000), null);
  assert.equal(coverageShare(940, 1000), 0.94);
});

test("a 2400-row section is cut in three crops of at most 1000 rows", () => {
  const source = { sections: [{ i: 0, name: "Hero", y: 100, h: 2400, path: [0] }] };
  const rendered = { sections: [{ i: 0, name: "Hero", y: 140, h: 2300, path: [0] }] };
  const crops = sectionCrops(source, rendered);

  assert.equal(crops.length, 3);
  assert.deepEqual(crops.map((c) => c.n), [1, 2, 3]);
  assert.ok(crops.every((c) => c.source.height <= 1000 && c.rendered.height <= 1000));
  assert.deepEqual(crops.map((c) => c.source.y), [100, 1100, 2100]);
  assert.deepEqual(crops.map((c) => c.rendered.y), [140, 1140, 2140]);

  // Never scaled: the crop is the image's own rows at its own width.
  const img = image(390, 2600, (y) => y % 256);
  const piece = cropRows(img, crops[1].source.y, crops[1].source.height);
  assert.equal(piece.width, 390);
  assert.equal(piece.height, 1000);
  assert.equal(piece.data[0], 1100 % 256);
});

test("sections pair by name before place", () => {
  const source = { sections: [{ i: 0, name: "A", y: 0, h: 100 }, { i: 1, name: "B", y: 100, h: 100 }] };
  const rendered = { sections: [{ i: 0, name: "B", y: 0, h: 100 }, { i: 1, name: "A", y: 500, h: 100 }] };
  const [a] = sectionCrops(source, rendered);
  assert.equal(a.rendered.y, 500);
});

// An RGBA image of `height` rows whose row y is grey level `shade(y)`.
const image = (width, height, shade) => {
  const data = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y++) {
    const v = shade(y);
    for (let x = 0; x < width; x++) data.set([v, v, v, 255], (y * width + x) * 4);
  }
  return { width, height, data };
};

const stripes = (y) => (Math.floor(y / 30) % 2 ? 40 : 220) + (Math.floor(y / 90) % 3) * 10;
// Ten-row blocks of unrelated greys: no shift of it matches itself.
const noise = (y) => Math.floor(((Math.abs(Math.sin((Math.floor(y / 10) + 1) * 12.9898) * 43758.5453)) % 1) * 256);

test("a header 40 px taller costs its rows, not the page below", () => {
  const source = image(48, 1200, (y) => (y < 100 ? 0 : stripes(y)));
  const rendered = image(48, 1240, (y) => (y < 140 ? 0 : stripes(y - 40)));
  const aligned = alignedDiff(source, rendered, { image: false });
  assert.ok(aligned.mismatch < 0.1, `aligned mismatch ${aligned.mismatch}`);
});

test("masked regions are left out and reported", () => {
  const source = image(40, 400, stripes);
  const rendered = image(40, 400, (y) => (y < 100 ? 128 : stripes(y)));
  const masks = [{ x: 0, y: 0, w: 40, h: 100 }];
  const result = alignedDiff(source, rendered, { sourceMasks: masks, renderedMasks: masks, image: false });
  assert.equal(result.differing, 0);
  assert.equal(result.masked, 0.25);
});

// design.md D6: the band search window is 60 rows.
test("a section 150 px lower costs its pixels; one 40 px lower does not", () => {
  const source = image(48, 1200, (y) => (y < 100 ? 0 : noise(y)));
  const lower = (by) => image(48, 1200 + by, (y) => (y < 100 + by ? 0 : noise(y - by)));
  assert.ok(alignedDiff(source, lower(40), { image: false }).mismatch < 0.1);
  const far = alignedDiff(source, lower(150), { image: false }).mismatch;
  assert.ok(far > 0.1, `a 150 px shift costs ${far}`);
  // The old 400-row window found it, and charged nothing.
  assert.equal(alignedDiff(source, lower(150), { image: false, search: 400 }).mismatch, 0);
});

// design.md D3: pager screens are told apart by pixel share, not a hash.
test("two screens under 1% apart are one screen; a new panel is another", () => {
  const screen = image(100, 100, noise);
  const nudged = image(100, 100, noise);
  for (let x = 0; x < 50; x++) nudged.data.set([255, 0, 0, 255], (10 * 100 + x) * 4); // 0.5% of the pixels
  const other = image(100, 100, (y) => 255 - noise(y));
  assert.equal(sameScreen(screen, nudged), true);
  assert.equal(sameScreen(screen, other), false);
  // Two pastel panels 17 apart in one channel are two screens.
  const pastel = (r) => {
    const img = image(100, 100, () => 0);
    for (let i = 0; i < img.data.length; i += 4) img.data.set([r, 255, 221, 255], i);
    return img;
  };
  assert.equal(sameScreen(pastel(238), pastel(255)), false);
});

// design.md D2: each crop pair's mismatch, its masks moved into the piece.
test("a crop pair's mismatch is its own pieces' aligned difference", () => {
  const source = image(40, 200, noise);
  const same = image(40, 200, noise);
  const half = image(40, 200, (y) => (y < 100 ? noise(y) : 128));
  assert.equal(cropMismatch(source, same), 0);
  const differs = cropMismatch(source, half);
  assert.ok(differs > 0.3 && differs <= 0.5, `half the piece differs: ${differs}`);
  // A mask at page rows 1100..1200 is rows 100..200 of a piece cut at 1000.
  const masks = [{ x: 0, y: 1100, w: 40, h: 100 }];
  assert.equal(cropMismatch(source, half, { sourceY: 1000, renderedY: 1000, sourceMasks: masks, renderedMasks: masks }), 0);
});

test("a declared stacking order is a layer; a plain absolute box is not (design/FR-424)", () => {
  const body = h(
    "body",
    { box: [0, 0, 390, 900] },
    h("section", { box: [0, 0, 390, 400], style: { position: "relative", zIndex: "2" } },
      h("h1", { box: [16, 300, 358, 160], text: "Headline" })),
    h("section", { box: [0, 400, 390, 400] },
      h("p", { box: [16, 420, 358, 40], text: "Next" }),
      h("span", { box: [16, 420, 80, 20], text: "Label", style: { position: "absolute" } })),
    h("div", { box: [0, 800, 390, 60], style: { display: "flex" } },
      h("span", { box: [0, 800, 100, 60], text: "Item", style: { zIndex: "1" } })),
    h("div", { box: [0, 860, 390, 40], style: { position: "sticky" } }, h("a", { box: [0, 860, 80, 40], text: "Top" })),
  );
  const byText = new Map(facts(body).elements.map((f) => [f.text, f]));
  assert.ok(byText.get("Headline").layer > 0);
  assert.equal(byText.get("Next").layer, undefined);
  assert.equal(byText.get("Label").layer, undefined);
  assert.ok(byText.get("Item").layer > 0);
  assert.ok(byText.get("Top").layer > 0);
  assert.equal(new Set(["Headline", "Item", "Top"].map((t) => byText.get(t).layer)).size, 3);
});

test("text under aria-hidden is recorded ah", () => {
  const body = h(
    "body",
    { box: [0, 0, 390, 400] },
    h("div", { box: [0, 0, 390, 100], attrs: { "aria-hidden": "true" } }, h("span", { box: [0, 0, 100, 40], text: "Deco" })),
    h("p", { box: [0, 200, 390, 40], text: "Read" }),
  );
  const byText = new Map(facts(body).elements.map((f) => [f.text, f]));
  assert.equal(byText.get("Deco").ah, true);
  assert.equal(byText.get("Read").ah, undefined);
});
