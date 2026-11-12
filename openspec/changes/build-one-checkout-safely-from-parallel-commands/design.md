## Context

`keep_consolidated/1` (`mix.exs`) exists because compiling a path
dependency deletes the root's consolidated protocols under Mix 1.20.4
(`testing/FR-1053`). It renames `Mix.Project.consolidation_path()` to
`<path>.<os pid>`, runs `deps.loadpaths`, and renames it back when the
path is still missing. A second OS process in that window sees no
`consolidated` directory, or writes a fresh one that the first then
replaces.

This is a hypothesis from the code; task 1.1 reproduces it before any
fix.

## Decisions

### D1. An OS-level lock beside the build path

The lock is an exclusive `flock`-style lock on a file next to the
consolidation path, held for the rename, the `deps.loadpaths` run and the
restore. It is released by the kernel when the process dies, as the heavy
run lock is (`testing/FR-935`). A process that waits prints who holds the
lock after 5 s.

### D2. One rerun, not a loop

The `environment` signature matches a `File.Error` whose path contains
`/consolidated/`. The gate step runs once more; a second failure is red
as before, so a real fault is not hidden.

## Risks

- Serialising `deps.loadpaths` slows parallel commands by the length of
  one load (about 1 to 2 s on a warm build). The rehearsals of 41
  changes take seconds of waiting, not a rerun.
