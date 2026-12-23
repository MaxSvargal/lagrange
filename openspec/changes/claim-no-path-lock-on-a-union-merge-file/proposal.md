## Why

On 2026-12-02 about 08:00Z the RESHER runner journal on 130 showed 10 RESHER changes (15, 151, 166 and 7 more) waiting "on the path lock of docs/agents/measurements.md" held for change 11-create-item-catalog-and-spreadsheet-import. RESHER's `.gitattributes` sets `docs/agents/measurements.md merge=union`: two branches that each append rows merge without a conflict (`verification/FR-1292`), so a lock on that path serializes ten changes for nothing. Lagrange already treats a union file as mergeable when it answers a base conflict (`packages/lagrange_loop/lib/lagrange/loop/base_rule.ex:9`, `:85`; archived change `2026-11-30-union-merge-append-only-logs`), but `Lagrange.Loop.Locks.claim/2` (`packages/lagrange_loop/lib/lagrange/loop/locks.ex`, removed by `551b18e7d3`: a change starts without path locks since, so this draft is a candidate to drop) made a `path:` lock for every path an open task names, and its prefix overlap refuses every other claim on that path.

## Evidence

- 10 changes waiting on one `path:docs/agents/measurements.md` lock, RESHER runner journal on 130, 2026-12-02 about 08:00Z.
- `docs/agents/measurements.md merge=union` in RESHER's `.gitattributes`.

## What Changes

- **No path lock on a union file (`coding-loop/FR-2050`).** `claim/2` reads `git check-attr merge` once in the repository root for every regular file its open tasks name, and makes no `path:` lock for a file whose value is `union`. A directory, a missing file, a path outside the repository or a failed call keeps its lock, as before.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2050` (added); it narrows the `path:` locks of `coding-loop/FR-402`.

## Non-Goals

- Other merge drivers (`bookkeeping`, custom drivers): a driver can still fail; only the built-in `union` never stops a merge.
- Directories: a directory lock covers files that are not union.
- The `shape:`, `migration`, `exclusive` and `req:` locks.

## Metric

- Changes waiting on a path lock of a union file: 10 on 2026-12-02. Target 0.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/locks.ex`: `claim/2` filters union files.
- `packages/lagrange_loop/test/lagrange/loop/claim_derivation_test.exs`: three scenarios.
