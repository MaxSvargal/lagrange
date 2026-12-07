# Design

`seed_slot/4` empties the slot's `deps/` and then links the seed's tree file
by file. A process still running in a reused slot (a stopped run's
`mix deps.get`) can write a file back in between. The file is the same
dependency at the same lock key, so the seed's copy replaces it.

## Evidence

- `journalctl --user` on 217, 2026-12-07: `File.CopyError` from
  `_loop/warm/<key>/deps/heroicons/.git/objects/pack/pack-*.idx` to
  `_loop/slots/axonn-98371187/3/deps/heroicons/...`, and from
  `.../deps/ash_sandbox/.git/objects/pack/pack-*.rev` to
  `_loop/slots/lagrange-791e6889/5/...`: `permission denied`.
- The seed and the slots share one ext4 file system, the seed's pack files
  are mode 0444 with one link: the link failed on an existing file, not on
  the device or the link count.

## Forward review

### Related changes

- `start-loop-worktrees-from-a-warm-build`: the seed this one makes robust.
- `retry-a-failed-in-progress-change`: retries a change whose slot failed;
  this one removes one cause of the failure.

### Options

Two-way door: seeding into a fresh directory and renaming it over `deps/`
also isolates the slot, but a writer still running there recreates `deps/`
between the removal and the rename. Replacing file by file is one clause
and settles both cases.

### Load and time budget

One extra `rm` and `ln` only for a file that failed to link.

### Complexity

O(files of the seed), as before.

### Resource bounds

None new.

### Recursion and re-entry

None.

### Failure and degraded mode

A file that still fails to link is copied; a copy that fails raises as
before.

### Security and tenancy

None: files of one slot under the loop user.

### Public interface

`Lagrange.Loop.Warm.link_file/2`.

### Observability

The loop's `prepared` event, as before.

### Second and third step

None planned.
