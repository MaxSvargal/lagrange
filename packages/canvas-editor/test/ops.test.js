import { test } from "node:test"
import assert from "node:assert/strict"
import * as ops from "../src/ops.js"
import { random, generate, host, node, snapshot } from "./tree.js"

const anyOp = (rand, tree) => {
  const ids = tree.all().map((el) => el.id)
  const address = rand.pick(ids)
  switch (rand.int(0, 7)) {
    case 0: return ops.move(address, rand.pick(ids), rand.int(-1, 4))
    case 1: return ops.remove(address)
    case 2: return ops.duplicate(address)
    case 3: return ops.resize(address, rand.pick([{ width: "20px" }, { height: "3rem" }, { width: "", height: "1px" }, { left: "4px", top: "9px" }]))
    case 4: return ops.content(address, [{ text: "new " }, { text: rand.pick(["a", "b"]), format: "strong" }])
    case 5: return ops.style(address, "color", rand.pick(["", "red"]))
    case 6: return ops.attribute(address, "src", rand.pick([null, "/assets/a", "/assets/b"]))
    default: return ops.image(address, rand.int(-1, 4), "/assets/c", "A loaf")
  }
}

test("applying an op and then its inverse gives back the original tree", () => {
  for (let seed = 1; seed <= 2000; seed++) {
    const rand = random(seed)
    const root = generate(rand)
    const tree = host(root)
    const original = snapshot(root)
    const op = anyOp(rand, tree)
    const before = ops.capture(op, tree)
    const result = ops.apply(op, tree)

    if (!result.ok) {
      assert.deepEqual(snapshot(root), original, `seed ${seed}: a refused ${op.kind} changed the tree`)
      continue
    }

    const back = ops.apply(ops.invert(op, before, result.made), tree)
    assert.ok(back.ok, `seed ${seed}: the inverse of ${op.kind} was refused`)
    assert.deepEqual(snapshot(root), original, `seed ${seed}: ${op.kind} did not invert`)
  }
})

test("a move into its own descendant is refused", () => {
  const root = generate(random(7))
  const tree = host(root)
  const child = root.children[0]
  if (!child) { return }
  assert.deepEqual(ops.apply(ops.move(root.id, child.id, 0), tree), { ok: false, reason: "into itself" })
})

test("the root cannot be removed or duplicated", () => {
  const root = generate(random(3))
  const tree = host(root)
  assert.equal(ops.apply(ops.remove(root.id), tree).ok, false)
  assert.equal(ops.apply(ops.duplicate(root.id), tree).ok, false)
})

test("a move index counts element children and is clamped", () => {
  const a = node("a"), b = node("b"), c = node("c"), root = node("r")
  const tree = host(root)
  for (const el of [a, b, c]) { tree.insert(root, el, root.children.length) }
  ops.apply(ops.move("a", "r", 99), tree)
  assert.deepEqual(root.children.map((el) => el.id), ["b", "c", "a"])
  ops.apply(ops.move("a", "r", 1), tree)
  assert.deepEqual(root.children.map((el) => el.id), ["b", "a", "c"])
})

test("plain drops the live node a restore carries", () => {
  assert.deepEqual(ops.plain({ kind: "restore", address: "x", to: "r", index: 0, node: {} }),
    { kind: "restore", address: "x", to: "r", index: 0 })
})

test("a resize carries a positioned element's offsets and undoes them", () => {
  const root = node("root", [node("pin")])
  const tree = host(root)
  const op = ops.resize("pin", { left: "40px", top: "12px" })
  assert.deepEqual(op, { kind: "resize", address: "pin", left: "40px", top: "12px" })
  const before = ops.capture(op, tree)
  ops.apply(op, tree)
  assert.equal(tree.resolve("pin").left, "40px")
  ops.apply(ops.invert(op, before), tree)
  assert.deepEqual(snapshot(root), snapshot(host(node("root", [node("pin")])).resolve("root")))
})

test("a write reaches every node its address renders", () => {
  const items = [node("a"), node("b"), node("c")]
  const root = node("list", items)
  const tree = { ...host(root), rendered: (address) => (address === "a" ? items : []) }
  ops.apply(ops.resize("a", { width: "160px" }), tree)
  ops.apply(ops.style("a", "color", "red"), tree)
  assert.deepEqual(items.map((el) => el.width), ["160px", "160px", "160px"])
  assert.deepEqual(items.map((el) => el.styles.color), ["red", "red", "red"])
})
