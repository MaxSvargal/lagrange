## Forward review

### Related changes

- `coding-loop/FR-826` and `coding-loop/FR-12243` retry a commit the machine refused; this one retries a commit that gave no answer.

### Options

The retry stands in `Git.run/3`, which every bounded commit of the runner passes. One in `Runner.committed/5` would miss the plan run, the merged base, the split and the archive.

### Load and time budget

At most one more commit, and only after a kill. The first try's build is kept, so the second compiles the rest.

### Resource bounds

Two tries of an hour each.

### Recursion and re-entry

n/a: the retry is one call and never repeats itself.

### Failure and degraded mode

A second kill fails with status 124 as before, with the last lines of the hook's log.

### Security and tenancy

The index lock is removed only for a commit that carries the runner's environment, whose worktree the loop holds.

### Public interface

None.

### Observability

The refusal names the bound and what the hook printed last.
