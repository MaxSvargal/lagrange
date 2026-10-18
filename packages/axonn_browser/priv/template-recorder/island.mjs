// A worker-drawn canvas's island, written down as data
// (`capture-copies-canvas-islands` D2, `design/FR-300`).
//
// Pure: no imports, no I/O. `encode` refers to nothing outside itself, so
// `capture.mjs` injects its source into the page, where a posted value is
// written down before `postMessage` detaches what it transfers.
//
//   * `encode(value, {canvasOf, portOf, imageUrl, isImage})`: JSON-safe
//     values as themselves; the handed-over canvas as `{$canvas: n}`, a
//     handed-over channel as `{$port: i}`, an image as `{$image: url}`, a
//     buffer or view as `{$bytes, type}`; anything else, an image without
//     a URL and a cycle as `{$unrecorded: typeName}`;
//   * `islandOf({worker, transfer, loaded, fetched, posts, ports,
//     drewAfter, firstFrameAt}, context)`: the snapshot's `island`, its
//     `loaded` and `fetched` deduplicated in first-load order, `messages`
//     the posts before the first frame, and `after` the `type`, `kind` or
//     `method` of the posts from then on. The first frame is the worker's
//     first draw, after its first `drewAfter` posts; without a draw, the
//     frame recorded at `firstFrameAt`. A port whose other end went to another worker
//     carries that `peer`: its worker, its start-up messages, its files and
//     the number `port` that end has in them.

export function encode(value, context = {}) {
  const { canvasOf = () => null, portOf = () => null, imageUrl = () => null, isImage = () => false } =
    context;
  const path = [];

  const typeName = (v) => {
    if (v === null) return "null";
    if (typeof v === "function") return "function";
    if (typeof v !== "object") return typeof v;
    return Object.getPrototypeOf(v)?.constructor?.name || "Object";
  };

  const base64 = (bytes) => {
    let binary = "";
    for (let i = 0; i < bytes.length; i += 0x8000)
      binary += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    return btoa(binary);
  };

  const plain = (v) => {
    const proto = Object.getPrototypeOf(v);
    return proto === null || proto === Object.prototype || Object.getPrototypeOf(proto) === null;
  };

  const write = (v) => {
    if (v === null || typeof v === "string" || typeof v === "boolean") return v;
    if (typeof v === "number") return Number.isFinite(v) ? v : { $unrecorded: "number" };
    if (typeof v !== "object" && typeof v !== "function") return { $unrecorded: typeName(v) };

    const canvas = canvasOf(v);
    if (canvas != null) return { $canvas: canvas };
    const port = portOf(v);
    if (port != null) return { $port: port };
    if (isImage(v)) {
      const url = imageUrl(v);
      return url ? { $image: url } : { $unrecorded: typeName(v) };
    }
    if (typeof v === "function") return { $unrecorded: "function" };

    if (v instanceof ArrayBuffer)
      return { $bytes: base64(new Uint8Array(v)), type: "ArrayBuffer" };
    if (ArrayBuffer.isView(v))
      return {
        $bytes: base64(new Uint8Array(v.buffer, v.byteOffset, v.byteLength)),
        type: typeName(v),
      };

    if (path.includes(v)) return { $unrecorded: "cycle" };
    if (!Array.isArray(v) && !plain(v)) return { $unrecorded: typeName(v) };

    path.push(v);
    try {
      if (Array.isArray(v)) return v.map((item) => (item === undefined ? null : write(item)));
      const out = {};
      for (const [key, item] of Object.entries(v)) if (item !== undefined) out[key] = write(item);
      return out;
    } finally {
      path.pop();
    }
  };

  try {
    return write(value);
  } catch {
    return { $unrecorded: typeName(value) };
  }
}

export function islandOf(
  { worker, transfer, loaded = [], fetched = [], posts = [], ports = [], drewAfter = null, firstFrameAt },
  context = {},
) {
  const drawn = drewAfter == null ? null : (posts[drewAfter]?.at ?? null);
  const cut = [firstFrameAt, drawn].filter((at) => at != null);
  const before = cut.length ? Math.min(...cut) : null;
  const startup = (at) => before == null || at < before;
  const own = (i, at) => (drewAfter == null ? startup(at) : i < drewAfter);
  const encoded = ({ at, value }) => ({ at, data: encode(value, context) });
  const messages = (list) => list.filter(({ at }) => startup(at)).map(encoded);
  const peerOf = (peer) =>
    peer && {
      worker: { url: peer.worker.url, options: peer.worker.options ?? {} },
      port: peer.port,
      loaded: [...new Set(peer.loaded ?? [])],
      fetched: [...new Set(peer.fetched ?? [])],
      messages: messages(peer.posts ?? []),
    };
  const after = [];
  for (const [i, { at, value }] of posts.entries()) {
    if (own(i, at) || !value || typeof value !== "object") continue;
    const name = value.type ?? value.kind ?? value.method;
    if (typeof name === "string" && !after.includes(name)) after.push(name);
  }

  return {
    worker: { url: worker.url, options: worker.options ?? {} },
    transfer: transfer ?? null,
    loaded: [...new Set(loaded)],
    fetched: [...new Set(fetched)],
    messages: posts.filter(({ at }, i) => own(i, at)).map(encoded),
    ports: ports.map((port) => {
      const { traffic = [], peer = null } = Array.isArray(port) ? { traffic: port } : port;
      return {
        traffic: traffic.map(({ dir, at, value }) => ({ dir, at, data: encode(value, context) })),
        ...(peer ? { peer: peerOf(peer) } : {}),
      };
    }),
    after,
  };
}
