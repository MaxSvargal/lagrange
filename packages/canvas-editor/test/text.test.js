import { test } from "node:test"
import assert from "node:assert/strict"
import { readdirSync, readFileSync, statSync } from "node:fs"
import { join } from "node:path"

const sources = (dir) =>
  readdirSync(dir).flatMap((name) => {
    const path = join(dir, name)
    return statSync(path).isDirectory() ? sources(path) : path.endsWith(".js") ? [path] : []
  })

test("text editing never reaches document.execCommand", () => {
  const src = new URL("../src", import.meta.url).pathname
  const callers = sources(src).filter((path) => /execCommand/.test(readFileSync(path, "utf8")))
  assert.deepEqual(callers, [])
})
