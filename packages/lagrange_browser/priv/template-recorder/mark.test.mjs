// node --test packages/lagrange_browser/priv/template-recorder/mark.test.mjs
// guards: design/FR-282
import { test } from "node:test";
import assert from "node:assert/strict";
import { drawMarks } from "./mark.mjs";

const crop = (width, height) => {
  const data = new Uint8Array(width * height * 4);
  for (let i = 0; i < data.length; i += 4) data.set([250, 250, 250, 255], i);
  return { width, height, data };
};

const pixel = (img, x, y) => [...img.data.subarray((y * img.width + x) * 4, (y * img.width + x) * 4 + 4)];

test("a mark outlines its box and leaves the inside as it was", () => {
  const input = crop(390, 600);
  const before = Uint8Array.from(input.data);
  const box = [100, 200, 120, 80];
  drawMarks(input, [{ n: 3, crop: "390-0-1-source.png", box }]);

  const [x, y, w, h] = box;
  // The outline, just outside each edge.
  for (const [px, py] of [[x - 1, y + h / 2], [x + w, y + h / 2], [x + w / 2, y + h], [x + w - 4, y - 1]]) {
    assert.notDeepEqual(pixel(input, px, py), [250, 250, 250, 255], `outline at ${px},${py}`);
  }
  // Inside the box, below the number's tag, nothing changed.
  for (let py = y + 24; py < y + h; py++) {
    for (let px = x; px < x + w; px++) {
      const i = (py * input.width + px) * 4;
      assert.equal(input.data[i], before[i], `inside at ${px},${py}`);
    }
  }
});

test("each number is drawn in its own tag", () => {
  const one = crop(200, 200);
  const two = crop(200, 200);
  drawMarks(one, [{ n: 1, box: [50, 80, 60, 60] }]);
  drawMarks(two, [{ n: 7, box: [50, 80, 60, 60] }]);
  assert.notDeepEqual(one.data, two.data);
});
