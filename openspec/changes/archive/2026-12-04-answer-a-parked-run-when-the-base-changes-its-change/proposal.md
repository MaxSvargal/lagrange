## Why

A run parked on an ask about its own change, most often "the change has no
approved contract", waits for a person or the orchestrator to answer even
after the base gained exactly what it asked for. Only an answer resumes a
parked run; the answer then brings the base into the worktree
(`bring_base/4`, `coding-loop/FR-253`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1099`, called from
`answered/4` at `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3129` and before each task at `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1000`).
So the loop already merges the base before the resumed turn; what is
missing is the resume itself.

MEASURED 2026-11-23 on dev1 (loop database `lagrange_loop_dev1`, RESHER
loop root `/home/dev1/loops/resher`; design.md, Evidence):

- RESHER runs 203 task 3.1, 217 task 2.2 and 220 tasks 1.1 and 2.1 parked
  asking for an approved contract. The orchestrator answered each by hand
  with "the approval is on main, merge main"; five answers were needed for
  run 9a72bf2c alone, and orchestrator answer units ran 5 to 34 minutes
  each (`orch-rs-ans*` units, 302 to 2021 s).
- Two of those answers came before main held the approved contract (203 on
  2026-11-22 22:00 UTC: main a5c0ed02 held only the status; the approved
  `contract.yaml` landed in 6c442acb at 04:10 UTC). The answer brought no
  base (no `base_merged` event) and the run parked again with the same ask
  within a second, and nothing in the run's record said the base had not
  moved.
- When main did hold the approval, the answer merged it: `base_merged`
  a5c0ed02 to d76cfa2a for 203 at 05:00 UTC and for 217 at 05:13 UTC,
  d76cfa2a to 47455a80 for 220 at 06:07 UTC.

## What Changes

- **The watch answers a parked run when the base changes its change**
  (`coding-loop/FR-797`). A run parks with the base commit it held. On a
  tick, for each waiting run with an undecided ask, when the base now
  differs from that commit in the change's own directory
  (`openspec/changes/<change>/`) and the base is not already in the run's
  branch, the watch records a decision on the ask by `rule:base-changed`
  naming the base commit, the commits and the paths that changed. The
  delivery of `coding-loop/FR-462` then resumes the run, and `answered/4`
  merges the base before the coder's turn. One such answer per run and base
  commit.
- **A resumed run says what base it got** (`coding-loop/FR-798`). Every
  delivery of an answer records one of `base_merged` (as today),
  `base_current` (the base is already in the branch) or `base_skipped` with
  the reason (`uncommitted changes in PATHS`, `a merge in progress`, `the
  base does not resolve`), and the coder's first prompt line of the turn
  names it, so an answer that claims a base the branch does not get is
  visible in the run's log and to the coder.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-797` and `coding-loop/FR-798` (added).
  `coding-loop/FR-797` adds a platform answer to the delivery of
  `coding-loop/FR-461` and `coding-loop/FR-462`
  (`hand-an-answer-back-to-the-watch`); `coding-loop/FR-798` adds events to
  `coding-loop/FR-253`.

## Non-Goals

- A stalled change, a loop that ended: approved
  `retry-a-stalled-change-when-its-base-moves` (`coding-loop/FR-476`)
  restarts it when its base moves. This change is for a run that is parked
  and waiting on an ask, which that change leaves out.
- Which ref is the base, and a base that cannot be resolved: draft
  `bring-the-base-by-its-mirror-ref` (`coding-loop/FR-748`,
  `coding-loop/FR-749`, branch `draft/answer-defects-1122`).
  `coding-loop/FR-798` only records the outcome.
- Approvals that do not write what the product's gate reads (RESHER 220:
  approval 99490189 set `status: approved` without a `contract.yaml`; 217:
  a proposed `contract.yaml` not yet approved). That is the product's
  approve task; a base change with no approval still answers the run once,
  and the run parks again with its reason.
- RESHER runs these rules only after its Lagrange pin includes
  `coding-loop/FR-461`: its pin 6c7f0bad2 does not, so its answers still
  run the coder's turn inside the answering unit. Raising the pin is RESHER
  change 217.

## Metric

- Hand answers whose only content is "the base has it, merge it": 7 on
  RESHER 2026-11-22/23 (design.md, Evidence); target 0. Falsified by a
  run whose base changed its change directory while it waited and that
  resumed only by a person's or the orchestrator's answer.
- Answers delivered with no base event: all of them today; target 0,
  falsified by an `answered` event with no `base_merged`, `base_current`
  or `base_skipped` after it in the same delivery.

## Impact

- lagrange_loop: `Lagrange.Loop.Runner` (`parked_on_base/3` and the park
  record keep the base commit; `bring_base/4` returns the outcome it now
  drops), `Lagrange.Loop.Watch` (the tick before the deliveries of
  `coding-loop/FR-462`), `Lagrange.Loop.Decide` (a `rule:base-changed`
  decision), the turn prompt.
- docs: `packages/lagrange_loop/README.md` (the base-changed answer and
  the base events).

## Consumers

- RESHER: its loop parks runs on contract approvals (203, 217, 220).
  Cost: one `git diff --quiet` per waiting run and base move per tick.
  Escape hatch: `loop: [base_changed_answer: false]` turns the rule off;
  the base events of `coding-loop/FR-798` stay.
