## Why

A rehearsal does not depend on the change it is recorded for.
`Lagrange.Loop.Rehearsal.run/3` builds the same scratch product with the
same one-task fixture for every change and records the tree hash of
`packages/lagrange_loop/lib`, the agent CLI version and the model
(`coding-loop/FR-246`). Yet each open change carries its own
`rehearsal.txt`, and each stale one costs its own agent turn.

MEASURED 2026-11-13 (orchestrator): one edit of `packages/lagrange_loop/lib`
made the rehearsal of all 41 open changes that hold one stale at once;
re-running them by hand took about 10 minutes at 4 in parallel. One
recorded rehearsal (`check-only-the-diffs-rehearsals-at-commit/rehearsal.txt`)
costs 63,626 tokens and 15 s of agent time, so 41 of them spend about
2.6 million tokens to learn one fact 41 times. `mix lagrange.land`
rehearses the pending changes one by one, each with its own `mix` run and
commit (`ops/lib/land.ex`, `rehearse/3`).

`check-only-the-diffs-rehearsals-at-commit` narrows which changes
`precommit` judges, and `coding-loop/FR-288` skips a finish rehearsal
already recorded for the tree. Neither shares one turn between changes.

## What Changes

- `mix lagrange.loop rehearse` takes several changes, or `--stale` for
  every open change whose record names another lib tree, and runs one
  rehearsal turn for all of them. A converged turn writes the same record
  into each named change's `rehearsal.txt`; a failed one writes none and
  names them all (`coding-loop/FR-351`).
- `mix lagrange.land` rehearses its pending changes through that one
  turn and commits their records in one commit.

## Non-Goals

- Changing what `loop.rehearsal` grades or the record's content
  (`coding-loop/FR-246`).
- Moving the record out of the change directories.
- Rehearsing per change on purpose: no rehearsal reads the change today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-351`, one rehearsal turn serves
  every change on one lib tree.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex`: `run/3` takes a
  list of changes and records each.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `rehearse
  CHANGE...` and `rehearse --stale`.
- lagrange_ops, `ops/lib/land.ex`: `rehearse/3` runs one `rehearse` over
  `LoopRehearsal.pending/2` and makes one commit; its scenario lives in
  `ops/test/land_rehearsal_once_test.exs`.

## Target

Agent turns spent on rehearsals after one lib edit with N stale changes:
1, not N. Tokens per lib edit below 100,000 for rehearsal (from about
2.6 million for 41 changes), and the land's rehearsal phase under 1
minute.
