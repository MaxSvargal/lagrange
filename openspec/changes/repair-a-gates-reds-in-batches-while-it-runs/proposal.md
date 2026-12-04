## Why

A loop gate after a coder's turn runs with `GATEHOUSE_LOOP=1`, so it
keeps going after its first red (`gates/FR-019`), and the runner hands
the coder every finding only when the whole gate ends
(`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:30`). On 217 a
product gate takes 16 to 60 minutes; on 2026-11-29 the Axonn push gate
named its first red (Axonn `test/axonn/engine/roles/model/identity_test.exs`, line 104) at minute 9 and two more
by minute 10, and the coder that could fix them sat idle until the end.

The gate already knows each red within seconds: `Gatehouse.FailFast`
appends a `lane_red` event with its step, lane, file and first test and
prints `red:` (`packages/gatehouse/lib/gatehouse/fail_fast.ex:88`,
`testing/FR-1123`). Nothing reads it while the gate runs.

Sending each red the moment it appears would resume the coder once per
lane, re-reading its cached prefix every time, and would hand it reds
that pass alone. The operator, 2026-11-29 (translated): "Can we react
to problems at the platform level before the prepush finishes, passing
errors to the right agent as soon as we see them, without waiting for
the full run? We can batch the tasks with errors so as not to spam the
agents and to save tokens."

## What Changes

- **`coding-loop/FR-1552`: the runner reads a gate's reds while it
  runs.** It follows the gate's `lane_red` events and groups them by
  file for the task under check, dropping a test on the product's known
  failures ledger and a file already sent.
- **`coding-loop/FR-1553`: reds go to the coder in batches.** A batch
  closes at 3 distinct files or 90 s after its first red, whichever is
  first, and resumes the coder's session once with every red in it,
  each marked "failed under the gate's load: rerun it alone first". A
  red that arrives during a coder's turn waits for the next batch;
  a turn is never interrupted. At most 2 early batches run per gate;
  later reds go into the gate's final findings as today. An early
  batch counts as a repair round.
- **`coding-loop/FR-1554`: an early repair edits only a tree the gate
  does not read.** When the gate runs on a seat or on a private copy,
  the batch starts at once; when it runs in the worktree itself, the
  batch waits for the gate's end and goes out as one prompt, as today.
- **`coding-loop/FR-1555`: the final findings drop what the early
  repair proved.** When the gate ends, a file the early repair changed
  and proved green with `mix gatehouse.affected --since TREE` plus the
  file itself leaves the final findings; the next full gate runs on the
  repaired tree as today.

## Non-Goals

- A person's or the orchestrator's push gate: it prints `red:` lines
  already; routing them to a lane is a later change.
- The alone reruns and the overload verdict: `testing/FR-1302`,
  `testing/FR-1422`, unchanged.
- Fail-fast of a person's local run: `testing/FR-1123`, unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1552` to `coding-loop/FR-1555` (added).

## Consumers

- Lagrange, Axonn and Reelsberry loops on 217: every task gate whose
  route is a seat. Cost: one event follower per gate, at most two extra
  resumes per gate. Escape hatch: `loop: [early_reds: false]` keeps
  today's end-of-gate findings.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Minutes from a gate's first red to its coder's repair start | the gate's remaining wall time (up to 50 on 2026-11-29) | at most 2 for a seat-routed gate |
| Coder resumes per red gate | 1 | at most 3 |
| Tasks whose next full gate is green after an early repair | not counted | counted per day |
