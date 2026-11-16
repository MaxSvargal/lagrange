## Why

On 2026-11-12 the RESHER loop host stopped deploying staging with "staging
waits: prepush failed on 045e9de's tree". The tree was green. `Staging`
grades a head the verdict record does not hold by running `prepush` in its
scratch worktree `<root>.loop/staging` (`coding-loop/FR-045`), but it never
prepared that worktree: a fresh one has no `deps/`, mix exits 1 with "the
dependency is not available, run mix deps.get" before any gate step runs,
and `Verdicts.record` stored `failed` for the head's tree. Every later tick
read that verdict, so staging never deployed that main.

## What Changes

- Before `prepush` grades the scratch worktree, the staging deploy prepares
  it as a loop worktree is prepared (`Lagrange.Loop.Worktree.prepare/2`:
  `mix deps.get`, `mix compile`, `mix gatehouse.githooks` under
  `MIX_ENV=test`, and the product's `assets/node_modules`).
- A failed preparation, and a gate run that names no failing step (it ended
  before any step ran, or ended `environment`), record no verdict. The tick
  waits with a reason that names what failed and its last output line,
  records a `staging_not_graded` event, and retries after a backoff of 5
  minutes, doubling per further try of the same head, at most 60 minutes.
- No hold and no inbox item: the next try repairs a passing outage.

## Non-Goals

- Repairing a verdict already recorded wrongly, such as the one on 045e9de's
  tree on the RESHER loop host; this change stops new ones.
- Changing the deploy step's own `mix deps.get`.
- Grading on a verify host.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-320`.

## Impact

`packages/lagrange_loop`: `Lagrange.Loop.Staging` (grading the head) and
`Lagrange.Loop.Worktree` (`prepare/2` takes the command runner as an
option). Both the watch's staging deploy and `mix lagrange.loop deploy
--staging` grade through the same path.

## Consumers

- `examples/gatehouse_phoenix`, the canary product: a loop that grades its
  staging head in a fresh scratch worktree gets a verdict on the tree, not on
  the missing `deps/`.
  Cost: one deps fetch and compile in the scratch worktree per head graded,
  which `prepush` needs anyway; `deps/` and `_build/` survive between heads.
  Escape hatch: none needed; a failure waits and retries.
- RESHER's loop host: staging deploys a green main again after one prepared
  grading of its tree.
  Cost: as for the canary.
