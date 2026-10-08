import { test } from "node:test"
import assert from "node:assert/strict"
import { fromSegments, toSegments, retext } from "../src/units.js"

const span = "<span class=\"x\">"

test("an edit outside an inline element keeps it", () => {
  const units = fromSegments([{ text: "Hello " }, { text: "world", marks: [span] }])
  assert.deepEqual(toSegments(retext(units, "Hi world")), [{ text: "Hi " }, { text: "world", marks: [span] }])
})

test("an edit inside an inline element stays inside it", () => {
  const units = fromSegments([{ text: "Hello " }, { text: "world", marks: [span] }, { text: "!" }])
  assert.deepEqual(toSegments(retext(units, "Hello there!")), [{ text: "Hello " }, { text: "there", marks: [span] }, { text: "!" }])
})

test("text typed before a leading inline element joins it", () => {
  const units = fromSegments([{ text: "world", marks: [span] }])
  assert.deepEqual(toSegments(retext(units, "Big world")), [{ text: "Big world", marks: [span] }])
})

test("unchanged text is left as it was", () => {
  const segments = [{ text: "a" }, { br: true }, { text: "b", marks: ["strong"] }]
  assert.deepEqual(toSegments(retext(fromSegments(segments), "a\nb")), segments)
})

test("words the edit keeps keep their own markup", () => {
  const units = fromSegments([{ text: "Build " }, { text: "faster", marks: [span] }, { text: " today" }])
  assert.deepEqual(toSegments(retext(units, "Build much faster now")),
    [{ text: "Build much " }, { text: "faster", marks: [span] }, { text: " now" }])
})
