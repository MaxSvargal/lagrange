// node --test packages/lagrange_browser/priv/template-recorder/canvas.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { colourDistance, colors, frameChange, isBlank, moving, strip, verdict } from "./canvas.mjs";

const frame = (width, height, paint) => {
  const data = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const [r, g, b, a] = paint(x, y);
      data.set([r, g, b, a], (y * width + x) * 4);
    }
  }
  return { width, height, data };
};

const tiles = (shift) => frame(40, 40, (x, y) => (((x + shift) >> 3) + (y >> 3)) % 2 ? [220, 40, 40, 255] : [20, 20, 200, 255]);
const blank = () => frame(40, 40, () => [0, 0, 0, 0]);

test("identical frames are at distance 0 and do not change", () => {
  assert.equal(colourDistance(colors(tiles(0)), colors(tiles(0))), 0);
  assert.equal(frameChange(tiles(0), tiles(0)), 0);
  assert.equal(moving([tiles(0), tiles(0)]), false);
});

test("a shifted frame changes and moves", () => {
  assert.ok(frameChange(tiles(0), tiles(4)) > 0.1);
  assert.equal(moving([tiles(0), tiles(4)]), true);
});

test("a histogram sums to 1 and a transparent frame is blank", () => {
  const sum = colors(tiles(0)).reduce((a, b) => a + b, 0);
  assert.ok(Math.abs(sum - 1) < 1e-9);
  assert.equal(isBlank(blank()), true);
  assert.equal(isBlank(tiles(0)), false);
});

test("a blank or missing rendering of a drawn canvas is share 1", () => {
  const source = [tiles(0), tiles(4)];
  assert.deepEqual(verdict(source, [blank(), blank()]), { verdict: "blank", share: 1, moving: false });
  assert.equal(verdict(source, null).share, 1);
});

test("a rendering drawn like a moving source is no difference; a still one is", () => {
  const source = [tiles(0), tiles(4)];
  assert.equal(verdict(source, [tiles(0), tiles(4)]).share, 0);
  const still = verdict(source, [tiles(0), tiles(0)]);
  assert.equal(still.verdict, "still");
  assert.ok(Math.abs(still.share - 0.4) < 1e-9);
});

test("a strip lays frames side by side, each at most 360 px wide", () => {
  const wide = frame(720, 10, () => [1, 2, 3, 255]);
  const out = strip([wide, wide, tiles(0)]);
  assert.equal(out.width, 360 + 360 + 40);
  assert.equal(out.height, 40);
  assert.equal(out.data.length, out.width * out.height * 4);
});

test("a single source frame takes whether the source moves from the capture", () => {
  const still = verdict([tiles(0)], [tiles(0), tiles(0)], { sourceMoving: true });
  assert.equal(still.verdict, "still");
  assert.equal(verdict([tiles(0)], [tiles(0), tiles(0)]).share, 0);
});
