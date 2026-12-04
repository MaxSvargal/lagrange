## Context

The gate reports each red at once but the loop reads only its end.
This change follows the reds, batches them per task, and starts the
repair while the gate still runs where that is safe.

## Evidence

- Reported by the orchestrator, 2026-11-29: Axonn push gate to the 217
  ci mirror printed `red: affected_product: lane axonn-r4-2of2 failed,
  first in test/axonn/engine/roles/model/identity_test.exs`, line 104 of Axonn, at
  about 540 s, with two more reds by 600 s, on a gate of 16 to 60
  minutes.
- MEASURED 2026-11-29 from `origin/main` (`77d2f46e33`):
  `Gatehouse.FailFast.lane_red/2` appends the `lane_red` event
  (`packages/gatehouse/lib/gatehouse/fail_fast.ex:88`);
  `Lagrange.Loop.Gate.check/4` runs the gate with `GATEHOUSE_LOOP=1`
  and routes it to a seat or here
  (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:105`,
  `packages/lagrange_loop/lib/lagrange/loop/gate.ex:261`); the repair
  resumes the coder with the gate's findings
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2398`).

## Decisions

### D1. Following the reds (`coding-loop/FR-1552`)

The gate check starts a follower on the run's events file that reads
`lane_red` rows from the gate's start. For a seat-routed gate the
seat's events reach the loop through the seat report it already
streams. Each red is keyed by file; a test on the product's known
failures ledger is dropped, as the final findings drop it.

### D2. The batch (`coding-loop/FR-1553`)

A batch opens at its first red and closes at 3 distinct files or 90 s,
both settings under `loop: [early_reds: [files: 3, wait_s: 90,
batches: 2]]`. The prompt is `Prompt.repair/3` with the batch as its
findings and one added line per red: "failed under the gate's load:
rerun it alone first (`mix test FILE:LINE`); if it passes alone, leave
it and say so in the closing note". A red that arrives during a turn
joins the next batch. After `batches` early batches the follower keeps
recording but sends nothing more.

### D3. A safe tree (`coding-loop/FR-1554`)

`Gate.check/4` returns its route before it runs. A seat route or a
private copy frees the worktree, and the batch starts at once. A route
here holds every batch until the gate ends, then sends the gate's
findings as today, so no edit reaches a tree under test.

### D4. Merging the verdicts (`coding-loop/FR-1555`)

Each early repair ends with the runner's scoped check:
`mix gatehouse.affected --since TREE` plus the batch's files. When the
gate ends, its findings drop each file that check proved green. When
any finding is left, the next repair round gets it; when none is left,
the next full gate runs on the repaired tree. Early rounds count
against `repairs`.

## Risks

- A red that is a load flake costs one alone rerun in the coder's turn;
  the line of D2 tells the coder to leave it.
- A seat report that streams no events leaves the follower empty and
  the loop behaves as today.
