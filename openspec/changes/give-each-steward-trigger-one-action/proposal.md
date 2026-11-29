## Why

The loop host's steward (`coding-loop/FR-365`) builds its candidates as
every pair of a trigger row and a policy entry that matches it, and
considers each pair on its own: the state key is the entry and the trigger
(`packages/lagrange_loop/lib/lagrange/loop/steward.ex:291`,
`packages/lagrange_loop/lib/lagrange/loop/steward.ex:416`). On 2026-11-29
one ask matched two entries of the host policy: the base-conflict entry
answered it `merge main`, then the no-answer entry tried to close it (its
task was already ticked on main) and `Lagrange.Loop.Decide` refused with
`already decided by steward at ...`
(`packages/lagrange_loop/lib/lagrange/loop/decide.ex:359`). The steward
logged that refusal as `result close: failed`, counted a try and fed the
entry's failure streak (`packages/lagrange_loop/lib/lagrange/loop/steward/budget.ex:133`,
`coding-loop/FR-1613`), so a correct entry can back off for nothing and the
decision log fills with failures that are not.

A second defect shows in the same check: `mix lagrange.loop steward
--dry-run` started by the loop owner, which cannot write the host's
decision log, tries the log once per record and prints `could not write to
file "/var/lib/lagrange/steward/decisions.tsv": permission denied`
(`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1185`).

## What Changes

- **One action per trigger (`coding-loop/FR-1881`).** In a pass, a trigger
  goes to the first entry, in policy order, whose action ran on it, in this
  pass or an earlier one. A later entry that matches the same trigger skips
  it with `taken by ENTRY`: no verb, no decision row; a shadow pass lists
  the skip. An entry whose action escalated or was skipped takes nothing,
  so the next entry may act.
- **An already decided ask is a skip (`coding-loop/FR-1882`).** A verb
  refused with `already decided by ...` writes its result row as
  `skipped: ...`, marks the pair done, and counts no try, no thrash and no
  failure toward the entry's backoff.
- **A shadow pass with an unwritable decision log goes on
  (`coding-loop/FR-1883`).** A shadow run or pass checks once that it can
  write the decision log. When it cannot, its first record says so with the
  path and the reason, and the pass writes no decision row and decides
  every trigger as before; `--log PATH` names a log the caller can write.

## Non-Goals

- Changing which entries the host policy holds or their order; that is the
  `loop_host` role's setting.
- The act pass's own refusal of an unwritable audit (`coding-loop/FR-1615`),
  which stays.
- A lock between two steward processes on one trigger; one timer unit runs
  the steward.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1881` to `coding-loop/FR-1883`.

## Metric

- `result ...: failed: already decided` rows in the host decision log per
  day. Target 0 after landing.
- Decision rows per ask matched by two entries: target 2 (one start, one
  result).

## Impact

- `lagrange_loop`: `Lagrange.Loop.Steward`, `Lagrange.Loop.Steward.Audit`,
  `Lagrange.Loop.Steward.Shadow`.
- No resource, attribute, migration or host file. The state file keeps its
  shape; a skipped pair is a `done` value starting `skipped: `.
