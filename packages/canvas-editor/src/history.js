// One gesture is one step. An entry is `{op, before, made, head}`: `head` is
// the recorded seq that the next reversal of this entry names, the op's own row
// at first, then each reversal in turn.

export function createHistory() {
  let past = []
  let future = []

  return {
    past: () => past.slice(),
    future: () => future.slice(),
    canUndo: () => past.length > 0,
    canRedo: () => future.length > 0,

    record(entry) {
      past.push(entry)
      future = []
      return entry
    },

    undo() {
      const entry = past.pop()
      if (entry) { future.push(entry) }
      return entry || null
    },

    redo() {
      const entry = future.pop()
      if (entry) { past.push(entry) }
      return entry || null
    },

    // Drops the newest step without making it redoable: a gesture whose write
    // was refused.
    discard(entry) {
      past = past.filter((each) => each !== entry)
      future = future.filter((each) => each !== entry)
    },

    clear() {
      past = []
      future = []
    },

    // Rebuilds both stacks from recorded rows, `{seq, reverses, ...}` in any
    // order: a row with `reverses` names the row it reverses.
    rebuild(rows) {
      past = []
      future = []
      const sorted = rows.slice().sort((a, b) => a.seq - b.seq)
      const entries = new Map()
      const rootOf = new Map()

      for (const row of sorted) {
        if (row.reverses == null) {
          const entry = { op: row.op, before: row.before, made: row.made, head: row.seq, row }
          entries.set(row.seq, entry)
          rootOf.set(row.seq, row.seq)
          past.push(entry)
          future = []
          continue
        }

        const root = rootOf.get(row.reverses)
        const entry = root === undefined ? undefined : entries.get(root)
        if (!entry || entry.head !== row.reverses) { continue }
        rootOf.set(row.seq, root)
        entry.head = row.seq

        if (past.includes(entry)) {
          past = past.filter((each) => each !== entry)
          future.push(entry)
        } else {
          future = future.filter((each) => each !== entry)
          past.push(entry)
        }
      }

      return this
    }
  }
}
