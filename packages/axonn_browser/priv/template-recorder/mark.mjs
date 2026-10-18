// Numbered marks on a capture step's crops (`make-capture-fixes-converge`
// D3, `Axonn.Design.Capture.Marks`).
//
//   node /opt/recorder/mark.mjs [workspace]
//
// Reads `<workspace>/marks.json`, `{crops: [name], marks: [{n, crop, box:
// [x, y, w, h]}]}`, and draws each mark on `<workspace>/crops/<crop>` in
// place: a 2 px outline just outside the box and the number in a filled tag
// at its top-left, outside the box where there is room. The colour is
// chosen per crop for contrast with what it is drawn over.
//
// `drawMarks` is pure (RGBA in, RGBA out) so `node --test mark.test.mjs`
// runs without the image's packages; pngjs is loaded only to run.
import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const OUTLINE = 2;
const SCALE = 3;

// 3x5 digits, rows top to bottom, bit 2 the left column.
const DIGITS = [
  [7, 5, 5, 5, 7],
  [2, 6, 2, 2, 7],
  [7, 1, 7, 4, 7],
  [7, 1, 7, 1, 7],
  [5, 5, 7, 1, 1],
  [7, 4, 7, 1, 7],
  [7, 4, 7, 5, 7],
  [7, 1, 1, 1, 1],
  [7, 5, 7, 5, 7],
  [7, 5, 7, 1, 7],
];

const COLOURS = [
  [230, 0, 122],
  [0, 160, 230],
  [255, 140, 0],
];

const luminance = ([r, g, b]) => 0.299 * r + 0.587 * g + 0.114 * b;

// The colour standing out most from the crop's mean.
export function contrastColour(img) {
  let sum = [0, 0, 0];
  let n = 0;
  for (let i = 0; i < img.data.length; i += 4 * 16) {
    sum = [sum[0] + img.data[i], sum[1] + img.data[i + 1], sum[2] + img.data[i + 2]];
    n++;
  }
  const mean = n ? sum.map((v) => v / n) : [255, 255, 255];
  const distance = (c) => Math.abs(c[0] - mean[0]) + Math.abs(c[1] - mean[1]) + Math.abs(c[2] - mean[2]);
  return COLOURS.reduce((best, c) => (distance(c) > distance(best) ? c : best), COLOURS[0]);
}

const set = (img, x, y, [r, g, b]) => {
  if (x < 0 || y < 0 || x >= img.width || y >= img.height) return;
  const i = (y * img.width + x) * 4;
  img.data[i] = r;
  img.data[i + 1] = g;
  img.data[i + 2] = b;
  img.data[i + 3] = 255;
};

const fill = (img, x0, y0, w, h, colour) => {
  for (let y = y0; y < y0 + h; y++) for (let x = x0; x < x0 + w; x++) set(img, x, y, colour);
};

function tag(img, n, x, y, colour) {
  const digits = String(n).split("").map(Number);
  const w = digits.length * 4 * SCALE + SCALE;
  const h = 7 * SCALE;
  const left = Math.max(0, x);
  const top = y - h >= 0 ? y - h : y;
  fill(img, left, top, w, h, colour);
  const ink = luminance(colour) > 140 ? [0, 0, 0] : [255, 255, 255];
  digits.forEach((d, k) => {
    DIGITS[d].forEach((row, ry) => {
      for (let cx = 0; cx < 3; cx++) {
        if (row & (4 >> cx)) fill(img, left + SCALE + k * 4 * SCALE + cx * SCALE, top + SCALE + ry * SCALE, SCALE, SCALE, ink);
      }
    });
  });
}

// `img` with each mark's box outlined outside its edges and numbered. The
// pixels inside a box are left as they were.
export function drawMarks(img, marks) {
  const colour = contrastColour(img);
  for (const { n, box } of marks) {
    const [x, y, w, h] = box.map(Math.round);
    fill(img, x - OUTLINE, y - OUTLINE, w + 2 * OUTLINE, OUTLINE, colour);
    fill(img, x - OUTLINE, y + h, w + 2 * OUTLINE, OUTLINE, colour);
    fill(img, x - OUTLINE, y, OUTLINE, h, colour);
    fill(img, x + w, y, OUTLINE, h, colour);
    tag(img, n, x - OUTLINE, y - OUTLINE, colour);
  }
  return img;
}

async function main(workspace) {
  const { PNG } = await import("pngjs");
  const spec = JSON.parse(await readFile(join(workspace, "marks.json"), "utf8"));
  for (const crop of spec.crops ?? []) {
    const marks = (spec.marks ?? []).filter((m) => m.crop === crop);
    if (marks.length === 0) continue;
    const path = join(workspace, "crops", crop);
    const png = PNG.sync.read(await readFile(path));
    drawMarks(png, marks);
    await writeFile(path, PNG.sync.write(png));
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await main(process.argv[2] ?? "/workspace");
}
