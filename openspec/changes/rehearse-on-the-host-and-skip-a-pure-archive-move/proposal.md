## Why

Two things made people rerun rehearsals by hand on the 2026-11-21 train.

- A local `mix lagrange.loop rehearse` fails when the live loop holds a
  table: the preflight's migration waits for a lock at most half the
  check's second (`packages/lagrange_loop/lib/lagrange/loop/preflight.ex:291`).
  `--on HOST` exists (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:53`)
  and `./.gatehouse.exs:229` names the handback host, but nothing falls back
  to it, so a person retypes the command with `--on`.
- `--stale` rewrote about 40 archived `rehearsal.txt` files. The
  selection names every change the diff touches once an accounting file
  changed, and judges a record stale when its tree is not the current one
  (`lagrange@c5bd47342e:ops/lib/loop_rehearsal.ex:148`). A change the train only archived, a
  pure rename into `openspec/changes/archive/`, was green on its tree and
  is judged again for nothing.

## What Changes

- **A locked local database falls back to the handback host
  (`coding-loop/FR-655`).** When the local preflight fails only because a
  migration lock was not granted, `rehearse` reruns that change on the
  handback host as `--on HOST` does and says so. `loop: [rehearse_on:
  :handback]` makes the host the default.
- **A pure archive move is not judged again (`coding-loop/FR-656`).** The
  rehearsal selection and the `loop.rehearsal` step skip a change whose
  only paths in the diff are renames, with no content change, from
  `openspec/changes/NAME/` into `openspec/changes/archive/DATE-NAME/`,
  when its record's last outcome is green. A move with any edit inside the
  archived directory is judged as today.

## Non-Goals

- Printing the archive path in the step's error: a separate fixes lane.
- Changing how a missing record is derived (`coding-loop/FR-389` of
  `derive-gate-records-on-the-proven-tree`): a change archived with no
  record is still rehearsed.
- Retrying any other preflight failure on the host.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-655` and `coding-loop/FR-656` (added).

## Impact

- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: the `rehearse` fallback.
- `packages/lagrange_loop/lib/lagrange/loop/preflight.ex`: a lock finding is told apart from other findings.
- `ops/lib/loop_rehearsal.ex`: `pending/2` and the step skip a pure move.

## Metric

`manual_rehearsal_reruns_per_train`, lower: commands a person typed to
rehearse again in one train (today at least 2 per train: the `--on`
retry and the archived rewrite cleanup). Falsified if the next two trains
still need a hand rerun for either cause.
