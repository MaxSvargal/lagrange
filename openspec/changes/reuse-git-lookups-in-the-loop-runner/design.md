## Context

See proposal.md, Why. `Lagrange.Loop.Git.run/3` is `System.cmd("git", ...)` for
every call; `Worktree.snapshot_tree/1` copies the index, runs `add -A` and
`write-tree` and asks `rev-parse --path-format=absolute --git-path index` first.

## Decisions

- **D1. The lookups are memoised by worktree path** in `:persistent_term`
  keyed `{Git, :paths, path}`, holding git dir, common dir and index path.
  They are fixed for a worktree's life; the entry is dropped when the runner
  removes the worktree. Alternative: derive them from `.git` by hand.
  Rejected: a worktree's `.git` is a file pointing elsewhere.
- **D2. A snapshot key is the worktree's stat signature.** The key is the mtime
  and size of the index file plus the newest mtime under the tracked paths the
  last `add -A` listed, read in one pass without spawning. An equal key returns
  the last tree. Any difference falls back to the full snapshot. A wrong hit
  is the risk: the key errs towards a miss (a touched file with the same
  content costs one spawn), never towards a hit.
- **D3. Built on `Gatehouse.Executable` when present.** The cache and the
  snapshot do not care how `git` is found.

## Risks

Filesystems with coarse mtime (1 s) could hide two writes in one second; the
key adds a size and the index's inode number, and a snapshot taken within one
second of the last write is never reused.
