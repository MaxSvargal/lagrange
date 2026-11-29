## Why

A non-trunk push runs `mix openspec.check` on the working tree
(`packages/gatehouse/priv/githooks/pre-push:36`). The check skips a tree
whose green verdict names the same working-tree hash, check build, fork
commit and actor (`openspec/specs/gates/spec.md:349`), but the hook never
asks about the trees it pushes: a push of a lane head from a checkout
whose working tree differs, or of several refs, reruns the whole check
although each pushed tree passed. And a check killed by load or a lock
fails the push with no finding at all, so the person pushes again and
waits again. On 2026-11-21 both happened on the same train push.

## What Changes

- **The hook keys on each pushed commit's tree (`gates/FR-066`).** For
  each pushed head of a non-trunk ref it looks up the last
  `openspec.check` verdict for that commit's tree hash and the current
  check build. A green one skips the run with a line naming the tree and
  the verdict's time. The check runs only for trees with no green verdict.
- **A failure with no finding is retried once.** A check run that exits
  non-zero and printed no finding line is run once more, with a line
  saying why; a second such failure fails the push and names both exits.

## Non-Goals

- The trunk path (`mix gatehouse.passed prepush HEAD`): one verdict per
  tree for trunk pushes is `record-one-verdict-per-tree` (`gates/FR-048`
  to `FR-051`).
- Retrying a run that printed findings: a finding is never retried.
- The gate rerun on overload of `rerun-only-load-sensitive-steps-on-overload`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-066` (added).

## Impact

- `packages/gatehouse/priv/githooks/pre-push`: the non-trunk branch calls one Mix task per push.
- `packages/gatehouse/lib/mix/tasks/`: a `gatehouse.passed openspec.check TREE` lookup, or an option of the existing `gatehouse.passed`.
- Verdict store: read only.

## Metric

`pre_push_wall_seconds`, lower: seconds the non-trunk pre-push hook
runs, from the hook's own start and end lines; plus false reds (pushes
that failed with no finding). Falsified if, over a week, the median
non-trunk push still runs the check on a tree with a green verdict.
