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
