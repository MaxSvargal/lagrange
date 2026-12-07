## Context

Two scripts carry two different stamps for one cache, both inside the tree. The starter's cache of `testing/FR-1599` keys
by the same hash under the user's cache.

## Decisions

- D1. The cache path is `${XDG_CACHE_HOME:-$HOME/.cache}/lagrange/collections/<hash>`, the path FR-1599 names, so the
  lint and the starter converge share a tree per hash.
- D2. The install keeps the existing fresh-dir-and-rename scheme of `ops/scripts/ansible-lint.sh:17-31`, so two runs at once
  leave one winner and no half tree.
- D3. The function lives beside `pins.sh` in `lagrange_host/priv/bin`, which products already source, so Axonn drops its own
  install lines instead of copying the new ones.

## Reuse record

Reused: the rename scheme and hash line of the Lagrange script, the cache path of FR-1599. Not used: a cache inside the
seat's clone (it is the tree that is cleaned).

## Enforcement

`ops/test/ansible_lint_script_test.exs` runs the script with a fake `ansible-galaxy` that counts calls and keys
`testing/FR-2049/S1` and `S2`.

## Forward review

### Related changes

- `install-the-starters-collections-from-a-cache-and-run-what-a-green-rerun-skipped`: the same cache key; untouched.

### Options

Two-way door: the script returns to the in-tree install by one revert.

### Load and time budget

Removes about 234 s per cold tree; one hash read per run.

### Complexity

O(1) lookups.

### Resource bounds

One tree per requirements hash under the user cache; old hashes stay until the keeper sweeps them.

### Recursion and re-entry

None.

### Failure and degraded mode

A galaxy failure on a cold hash fails the lint as now; a cached hash never reaches galaxy.

### Security and tenancy

The cache is per user and written by rename, so no tree reads a half install.

### Public interface

No public surface.

### Observability

The existing step time and the `ansible_lint_seconds` metric.

### Second and third step

The same function can serve any script that installs collections.
