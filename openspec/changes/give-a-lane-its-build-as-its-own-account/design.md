## Forward review

### Related changes

- `share-one-read-only-dependency-build-across-slots` shares the dependency build of the loop's slots, not the build of a lane.
- `clone` of the working trees (the lane-tree work of 2026-12-29) sets how the files are copied; this change sets as whom.

### Options

Two-way door: `--account` is an option; without it nothing changes, and one commit takes it back. Changing the owner of a finished copy needs root and is refused.

### Load and time budget

One copy in place of two: about 30 s and 228 MB less per lane.

### Complexity

One option passed to the copy that exists.

### Resource bounds

The copy's disk space, once per lane; the retention of lane worktrees is unchanged.

### Recursion and re-entry

n/a: the command starts no lane.

### Failure and degraded mode

A worktree the account cannot write is refused before the copy, so nothing half-made is left.

### Security and tenancy

The account comes from the caller and is run through the existing wrapper, which holds the list of allowed accounts. No mode is widened.

### Public interface

One new option of `mix gatehouse.lane.new`.

### Observability

The command prints the account that owns the build.

### Second and third step

The lane script drops its own copy (task 2.1).
