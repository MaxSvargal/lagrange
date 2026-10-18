// What a canvas draws, from its frames (`capture-canvas-animations` D1,
// D4, `design/FR-300`, `design/FR-303`). `capture.mjs` reads a source
// canvas's frames with it; `compare.mjs` judges a rendered canvas against
// its source with it.
//
// Pure: no imports, no I/O. A frame is a decoded RGBA image,
// `{width, height, data}` (what `pngjs`'s `PNG.sync.read` answers).
//
//   * `colors(frame)`: a 65-bin histogram, 4 levels per channel and one bin
//     for transparent pixels, as shares summing to 1;
//   * `colourDistance(a, b)`: half the L1 distance of two histograms, 0..1;
//   * `frameChange(a, b)`: the share of pixels whose channels moved more
//     than `CHANGE_LEVEL` between two frames, 1 for frames of two sizes;
//   * `isBlank(frame)`: one bin holds at least 98 % of the pixels;
//   * `moving(frames)`: any two frames in a row change more than
//     `MOVING_SHARE`;
//   * `strip(frames)`: the frames side by side, each scaled to at most
//     `STRIP_WIDTH` px wide;
//   * `verdict(source, rendered)`: `{verdict, share, moving}` for a source
//     canvas's frames and its pair's (none when the rendering has no
//     canvas): a blank or missing pair is share 1; otherwise 0.6 x colour
//     distance, plus 0.4 when the source moves and the pair does not.
//     `sourceMoving:` says whether the source moves when its frames here
//     are fewer than two (the comparison has one, cut from the source's
//     screenshot, and the capture's `moving`).

export const STRIP_WIDTH = 360;
export const CHANGE_LEVEL = 48;
export const MOVING_SHARE = 0.01;
const BLANK_SHARE = 0.98;
const TRANSPARENT = 64;

export function colors({ width, height, data }) {
  const bins = new Array(65).fill(0);
  const total = width * height;
  if (!total) return bins;
  for (let i = 0; i < total * 4; i += 4) {
    if (data[i + 3] < 16) {
      bins[TRANSPARENT]++;
    } else {
      bins[((data[i] >> 6) << 4) | ((data[i + 1] >> 6) << 2) | (data[i + 2] >> 6)]++;
    }
  }
  return bins.map((n) => n / total);
}

export function colourDistance(a, b) {
  let sum = 0;
  for (let i = 0; i < Math.max(a.length, b.length); i++) sum += Math.abs((a[i] ?? 0) - (b[i] ?? 0));
  return Math.min(1, sum / 2);
}

export function frameChange(a, b) {
  if (!a || !b || a.width !== b.width || a.height !== b.height) return 1;
  const total = a.width * a.height;
  if (!total) return 0;
  let changed = 0;
  for (let i = 0; i < total * 4; i += 4) {
    const delta = Math.max(
      Math.abs(a.data[i] - b.data[i]),
      Math.abs(a.data[i + 1] - b.data[i + 1]),
      Math.abs(a.data[i + 2] - b.data[i + 2]),
      Math.abs(a.data[i + 3] - b.data[i + 3]),
    );
    if (delta > CHANGE_LEVEL) changed++;
  }
  return changed / total;
}

export const isBlank = (frame) => Math.max(...colors(frame)) >= BLANK_SHARE;

export function moving(frames) {
  for (let i = 1; i < frames.length; i++) {
    if (frameChange(frames[i - 1], frames[i]) > MOVING_SHARE) return true;
  }
  return false;
}

export function strip(frames) {
  const scaled = frames.map((frame) => scale(frame, Math.min(1, STRIP_WIDTH / Math.max(1, frame.width))));
  const width = scaled.reduce((sum, f) => sum + f.width, 0);
  const height = Math.max(0, ...scaled.map((f) => f.height));
  const data = new Uint8Array(width * height * 4);
  let left = 0;
  for (const frame of scaled) {
    for (let y = 0; y < frame.height; y++) {
      const from = y * frame.width * 4;
      data.set(frame.data.subarray(from, from + frame.width * 4), (y * width + left) * 4);
    }
    left += frame.width;
  }
  return { width, height, data };
}

// Nearest neighbour: a strip is for looking at, not for measuring.
function scale({ width, height, data }, factor) {
  if (factor >= 1) return { width, height, data };
  const w = Math.max(1, Math.round(width * factor));
  const h = Math.max(1, Math.round(height * factor));
  const out = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    const sy = Math.min(height - 1, Math.floor(y / factor));
    for (let x = 0; x < w; x++) {
      const sx = Math.min(width - 1, Math.floor(x / factor));
      const from = (sy * width + sx) * 4;
      out.set(data.subarray(from, from + 4), (y * w + x) * 4);
    }
  }
  return { width: w, height: h, data: out };
}

const round = (n) => Number(n.toFixed(4));

export function verdict(source, rendered, { sourceMoving = moving(source) } = {}) {
  const sourceMoves = sourceMoving;
  if (!rendered || rendered.length === 0 || rendered.every(isBlank)) {
    return source.every(isBlank)
      ? { verdict: "like", share: 0, moving: false }
      : { verdict: "blank", share: 1, moving: false };
  }
  const renderedMoves = moving(rendered);
  const distance = colourDistance(colors(source[0]), colors(rendered[0]));
  const still = sourceMoves && !renderedMoves;
  const share = Math.min(1, 0.6 * distance + (still ? 0.4 : 0));
  const name = still ? "still" : share >= 0.05 ? "unlike" : "like";
  return { verdict: name, share: round(share), moving: renderedMoves };
}
