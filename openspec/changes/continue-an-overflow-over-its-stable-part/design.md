## Forward review

### Related changes

- `coding-loop/FR-469` puts a kept diff back on a split commit; this uses the same function.

### Options

Parking the run would ask a person about a conflict the committed side settles.

### Load and time budget

None on the clean path.

### Failure and degraded mode

A restore that fails without a conflict leaves the clean tree, and the whole diff stays under the run's ref.

### Recursion and re-entry

n/a: the bound of continued sessions is unchanged.

### Resource bounds

n/a: nothing new is kept.

### Security and tenancy

n/a: one worktree of one run.

### Public interface

None.

### Observability

The `split_kept_conflict` event names the paths, the ref and the reason.
