// node --test packages/lagrange_browser/priv/template-recorder/island.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { encode, islandOf } from "./island.mjs";

test("a cyclic object is unrecorded where it cycles, without overflowing the stack", () => {
  const value = { name: "root", list: [1] };
  value.self = value;
  value.list.push(value);

  const data = encode(value);

  assert.equal(data.name, "root");
  assert.deepEqual(data.self, { $unrecorded: "cycle" });
  assert.deepEqual(data.list, [1, { $unrecorded: "cycle" }]);
});

test("an object met twice without a cycle is written both times", () => {
  const shared = { a: 1 };
  assert.deepEqual(encode({ x: shared, y: shared }), { x: { a: 1 }, y: { a: 1 } });
});

test("a DataView round-trips its bytes, its window only", () => {
  const buffer = new Uint8Array([9, 1, 2, 3, 9]).buffer;
  const data = encode(new DataView(buffer, 1, 3));

  assert.equal(data.type, "DataView");
  assert.deepEqual([...Buffer.from(data.$bytes, "base64")], [1, 2, 3]);
});

test("a map, a date and a non-finite number are unrecorded by type", () => {
  assert.deepEqual(encode(new Map()), { $unrecorded: "Map" });
  assert.deepEqual(encode(new Date(0)), { $unrecorded: "Date" });
  assert.deepEqual(encode(Number.NaN), { $unrecorded: "number" });
});

test("after collects type, kind and method, once each, from the first frame on", () => {
  const island = islandOf({
    worker: { url: "https://a.example/w.js" },
    posts: [
      { at: 1, value: { type: "init" } },
      { at: 10, value: { type: "resize" } },
      { at: 11, value: { kind: "pointer" } },
      { at: 12, value: { method: "render" } },
      { at: 13, value: { type: "resize" } },
      { at: 14, value: "tick" },
    ],
    firstFrameAt: 10,
  });

  assert.deepEqual(island.after, ["resize", "pointer", "render"]);
  assert.deepEqual(island.messages.map((m) => m.data.type), ["init"]);
});

test("the worker's first draw ends start-up, after the posts it had received, whatever the recorder's frame", () => {
  const island = islandOf({
    worker: { url: "https://a.example/w.js" },
    posts: [
      { at: 1, value: { type: "init" } },
      { at: 1, value: { type: "preload" } },
      { at: 50, value: { type: "scroll" } },
      { at: 60, value: { type: "config" } },
    ],
    ports: [
      {
        traffic: [],
        peer: {
          worker: { url: "https://a.example/w.js#params=b" },
          port: 0,
          posts: [
            { at: 1, value: { $port: 0 } },
            { at: 55, value: { type: "late" } },
          ],
        },
      },
    ],
    drewAfter: 2,
    firstFrameAt: 100,
  });

  assert.deepEqual(island.messages.map((m) => m.data.type), ["init", "preload"]);
  assert.deepEqual(island.after, ["scroll", "config"]);
  assert.deepEqual(island.ports[0].peer.messages, [{ at: 1, data: { $port: 0 } }]);
});

test("without a first frame every post is a start-up message", () => {
  const island = islandOf({
    worker: { url: "https://a.example/w.js" },
    posts: [{ at: 5, value: { type: "a" } }, { at: 9, value: { type: "b" } }],
  });

  assert.equal(island.messages.length, 2);
  assert.deepEqual(island.after, []);
});

test("a port whose other end went to another worker carries that peer, its start-up messages and files", () => {
  const island = islandOf({
    worker: { url: "https://a.example/w.js#params=a" },
    posts: [{ at: 1, value: { type: "init" } }],
    ports: [
      { traffic: [{ dir: "in", at: 2, value: { type: "want" } }] },
      {
        traffic: [],
        peer: {
          worker: { url: "https://a.example/w.js#params=b" },
          port: 0,
          posts: [
            { at: 0, value: { $port: 0 } },
            { at: 20, value: { type: "late" } },
          ],
          loaded: ["https://a.example/b.js", "https://a.example/b.js"],
          fetched: ["https://cdn.example/t.webp"],
        },
      },
    ],
    firstFrameAt: 10,
  });

  assert.deepEqual(island.ports[0], { traffic: [{ dir: "in", at: 2, data: { type: "want" } }] });
  assert.deepEqual(island.ports[1].peer, {
    worker: { url: "https://a.example/w.js#params=b", options: {} },
    port: 0,
    loaded: ["https://a.example/b.js"],
    fetched: ["https://cdn.example/t.webp"],
    messages: [{ at: 0, data: { $port: 0 } }],
  });
});
