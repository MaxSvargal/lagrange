// node --test packages/lagrange_browser/priv/template-recorder/jpeg.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { decodeJpeg } from "./jpeg.mjs";

test("the scroll film crosses the page boundary as one byte buffer per frame", async (t) => {
  const saved = new Map(["createImageBitmap", "OffscreenCanvas"].map(key => [key, globalThis[key]]));
  t.after(() => {
    for (const [key, value] of saved) {
      if (value === undefined) delete globalThis[key];
      else globalThis[key] = value;
    }
  });
  const channels = new Uint8ClampedArray([42, 255, 3, 7, 255, 0, 90, 10, 255, 38]);
  const pixels = channels.subarray(1, 9);
  let closed = 0;
  let fail = false;
  globalThis.createImageBitmap = async () => ({ width: 2, height: 1, close() { closed++; } });
  globalThis.OffscreenCanvas = class {
    getContext() {
      return {
        drawImage() {},
        getImageData() {
          if (fail) throw new Error("no image data");
          return { data: pixels };
        },
      };
    }
  };
  const page = {
    async evaluate(work, arg) {
      const frame = await work(arg);
      assert.ok(frame.data instanceof Uint8Array);
      return structuredClone(frame);
    },
  };
  const frame = await decodeJpeg(page, Buffer.from("fixture"));
  assert.equal(frame.width, 2);
  assert.equal(frame.height, 1);
  assert.deepEqual(frame.data, Uint8Array.from(pixels));
  assert.equal(closed, 1);
  fail = true;
  await assert.rejects(decodeJpeg(page, Buffer.from("fixture")), /no image data/);
  assert.equal(closed, 2);
});
