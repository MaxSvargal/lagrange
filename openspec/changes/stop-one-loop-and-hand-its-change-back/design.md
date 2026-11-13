## Context

A loop is one `mix lagrange.loop run` of a line of changes, run by a unit
(`Loop.owner`); the watch claims each change (`Claims`), places
`change:` holds (`Spend`, `coding-loop/FR-282`) and reads a dead unit with
no `loop_ended` as an orphan to retry (`coding-loop/FR-273`). The
`intervention` event of `coding-loop/FR-275` already exists.

## Decisions

### D1. One module, `Lagrange.Loop.Stop`

`Stop.run(root, loop_id_prefix, opts)` reads the live loop through
`Loop :live`, stops `owner` with the same `systemctl --user stop` seam the
watch uses to read units (so tests use the shim that seam already has),
polls the unit state until inactive within a bound, then writes. Nothing
is written before the unit is confirmed inactive, so a failed stop leaves
the records true.

### D2. Order: unit, then records, then claim, then hold

Records follow the stop so a crash in between leaves a dead unit with a
live loop, which `coding-loop/FR-273` already repairs (and retries). The
claim is dropped last of the records and the hold is placed before the
claim is dropped, so the watch can never see a free, unheld change.

### D3. A new outcome `stopped`, not `failed`

`failed` triggers retry and an inbox item. `stopped` is a person's or the
orchestrator's decision. The orphan check skips loops with an outcome
(it already reads loops with no `loop_ended`); the outcome constraint
gains the atom. Existing rows are unaffected.

### D4. The hold is the existing `change:` hold

`--hold` writes the `Hold` row `Spend` writes (`by` set to the actor) and
`resume --change` lifts it, so nothing new is learned by the watch or
`status`. `Spend.held/3` already blocks the start.

### D5. Commits and worktree untouched

The command never calls a Git removal verb; a test asserts the branch sha
and the worktree listing are unchanged.

## Reuse record

`Claims.release/4`, `Spend.resume/3`, the hold insert in `Spend`, the
`intervention` helper and unit seam in the task and `Watch`.

## Enforcement

Scenarios `coding-loop/FR-395` to `FR-397` in
`packages/lagrange_loop/test/lagrange/loop/stop_test.exs`.

## Risks / Trade-offs

- A stop of the loop's unit while its agent is mid-write may leave an
  uncommitted partial file in the worktree; it is kept, not cleaned.
- The command runs where the database is. From a laptop the orchestrator
  reaches the server host through its host roles, not by a new remote
  path.

## Migration Plan

One constraint change on `loops.outcome` (no data change); roll out with
the next loop deploy.

## Open Questions

- Whether `--hold` should also exist without `--loop` (a bare hold for a
  change no loop has started yet). Recommendation: a later change; use
  `stop` only when a loop runs.
