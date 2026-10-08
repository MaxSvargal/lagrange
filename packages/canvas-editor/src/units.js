// Inline content as one unit per character, line break or locked part, so
// every edit is an array splice and the markup is rebuilt from the result.
import { normalize, isWrap } from "./segments.js"

export function fromSegments(segments) {
  const units = []
  for (const segment of segments) {
    if (segment.br) { units.push({ br: true }) } else if (segment.locked !== undefined) {
      units.push({ locked: segment.locked, label: segment.label })
    } else {
      for (const ch of Array.from(segment.text)) {
        units.push({ ch, marks: segment.marks || [], href: segment.href })
      }
    }
  }
  return units
}

export function toSegments(units) {
  return normalize(units.map((u) => {
    if (u.br) { return { br: true } }
    if (u.locked !== undefined) { return { locked: u.locked, label: u.label } }
    const segment = { text: u.ch }
    if (u.marks.length) { segment.marks = u.marks.slice() }
    if (u.marks.includes("a")) { segment.href = u.href || "" }
    return segment
  }))
}

const ORDER = ["a", "strong", "em", "u", "s", "code"]
const sorted = (marks) => [...marks.filter(isWrap), ...ORDER.filter((m) => marks.includes(m))]

// Adds `mark` over [start, end) unless every character there carries it,
// in which case it is removed.
export function toggle(units, start, end, mark, href) {
  const span = units.slice(start, end).filter((u) => u.ch !== undefined)
  if (!span.length) { return units }
  const all = span.every((u) => u.marks.includes(mark))
  return units.map((u, i) => {
    if (i < start || i >= end || u.ch === undefined) { return u }
    const marks = all ? u.marks.filter((m) => m !== mark) : sorted([...u.marks, mark])
    return { ...u, marks, href: mark === "a" ? (all ? undefined : href) : u.href }
  })
}

export function clear(units, start, end) {
  return units.map((u, i) => (i >= start && i < end && u.ch !== undefined ? { ch: u.ch, marks: u.marks.filter(isWrap) } : u))
}

export function insert(units, start, end, inserted) {
  return [...units.slice(0, start), ...inserted, ...units.slice(end)]
}

// The marks typed text takes at `at`: those of the character before it.
export function marksAt(units, at) {
  const before = units[at - 1]
  return before && before.ch !== undefined ? { marks: before.marks.filter((m) => m !== "a"), href: undefined } : { marks: [], href: undefined }
}

export const typed = (text, { marks, href }) => Array.from(text).map((ch) =>
  ch === "\n" ? { br: true } : { ch, marks, href })

const shown = (u) => (u.br ? "\n" : u.locked !== undefined ? u.label : u.ch)

const LIMIT = 4_000_000

// The edit script from `a` to `b` by longest common subsequence: `true` keeps
// the next of `a`, `false` drops it, a string inserts it.
function script(a, b) {
  if (a.length * b.length > LIMIT) { return [...a.map(() => false), ...b] }
  const width = b.length + 1
  const table = new Uint32Array((a.length + 1) * width)
  for (let i = a.length - 1; i >= 0; i--) {
    for (let j = b.length - 1; j >= 0; j--) {
      table[i * width + j] = a[i] === b[j] ? table[(i + 1) * width + j + 1] + 1
        : Math.max(table[(i + 1) * width + j], table[i * width + j + 1])
    }
  }
  const out = []
  let i = 0
  let j = 0
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] === b[j]) { out.push(true); i++; j++ } else if (j < b.length && (i === a.length || table[i * width + j + 1] >= table[(i + 1) * width + j])) {
      out.push(b[j]); j++
    } else { out.push(false); i++ }
  }
  return out
}

const styleOf = (u) => (u && u.ch !== undefined ? { marks: u.marks, href: u.href } : null)

// `units` rewritten to read `text`. Characters the edit keeps stay as they
// were; typed text takes the marks of the characters it replaces, else of
// those before it, else of those after it.
export function retext(units, text) {
  const owners = []
  for (const [index, u] of units.entries()) { for (const c of Array.from(shown(u))) { owners.push({ c, index }) } }
  const steps = script(owners.map((o) => o.c), Array.from(text))
  const out = []
  let typing = ""
  let replaced = null
  let at = 0
  const flush = (next) => {
    if (!typing) { return }
    const before = out[out.length - 1]
    const style = replaced || (before && before.ch !== undefined ? { marks: before.marks.filter((m) => m !== "a"), href: undefined } : null) ||
      styleOf(next) || { marks: [], href: undefined }
    out.push(...typed(typing, style))
    typing = ""
    replaced = null
  }
  for (const step of steps) {
    if (typeof step === "string") { typing += step; continue }
    const { index } = owners[at++]
    const u = units[index]
    if (step === false) { replaced = replaced || styleOf(u); continue }
    flush(u)
    if (u.locked === undefined) { out.push(u) } else if (out[out.length - 1] !== u) { out.push(u) }
  }
  flush(null)
  return out
}
