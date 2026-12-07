## Why

The owner ordered on 2026-12-07 (in Russian, translated: "Commits without
checks for each task, at the end one commit with checks and fixes for the
whole batch of problems."). The same day the owner widened it (translated
from Russian): "everything is done for loops by default". The loop runner
is the main target; lanes are secondary. Today each task commit in a lane is graded: the plugin's
`packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh:60-78` refuses a commit on top of a commit with a red precommit
verdict, and `packages/gatehouse_openspec/priv/claude_plugin/scripts/background-gate.sh:28-40` starts a full `mix gatehouse.run
precommit` after every commit.

Measured from `.git/gatehouse/events.jsonl` (repository: lagrange, the `.git/gatehouse` ledger of the main checkout) (`gate_run` precommit events on
lane branches), 2026-11-30 to 2026-12-07:

| | lanes | precommit runs per lane | gate minutes per lane | red runs per lane | median run | gate hours |
|---|---|---|---|---|---|---|
| Lagrange | 138 | 3.5 | 19 | 1.3 | 235 s | 43 in 7 days |
| Axonn | 57 | 4.6 | 14 | 1.5 | - | 13.7 |

A lane pays for the same steps three to five times, and each red run also
blocks the next task commit until the agent amends it.

Loop runs, measured on the 217 loop host (`~/loops/lagrange/.git/gatehouse/events.jsonl` and `~/loops/axonn/.git/gatehouse/events.jsonl`, `gate_run` events of source `precommit` on lanes `loop/*`, 2026-11-30 to 2026-12-07 06:20Z; the loop host records one lane per run):

| | loop runs | precommit runs per run | gate minutes per run | red runs per run | median run | gate hours |
|---|---|---|---|---|---|---|
| Lagrange | 192 | 3.7 | 34 | 1.05 | 454 s | 108.7 |
| Axonn | 56 | 7.6 | 17 | 0.75 | 9 s | 16.0 |

Of the Lagrange runs, 504 passed, 201 failed and 1 ended on the environment; of the Axonn runs, 382 passed and 42 failed.

## What Changes

- A loop run's task commits (`GATEHOUSE_ACTOR=runner`, `Gatehouse.CommitGate`) start no full gate; the runner's per-turn check is the task's own Verify tests plus the guards. At the end of the run, or of a batch of `batch_tasks` tasks, the runner runs one full precommit on the head and sends all findings to the coder in one fix turn, and reruns until green or the `repairs`, `finish_repairs` and park limits stop it. Landing still needs the recorded green verdict on the head.
- On a lane branch (any branch but the base), a plugin-session task commit
  starts no background precommit and is not refused for a red verdict on
  its parent. A subagent's commit (`GATEHOUSE_ACTOR=agent`) runs the
  `readonly` and `test_integrity` guards in the `pre-commit` hook and no
  other step, and records no verdict.
- The lane ends with one green `mix precommit` on its head; the agent fixes
  every finding in one pass and commits once more. The lane-push and landing
  checks of a green verdict on the head stay the single gate.
- The base branch keeps today's behaviour.

## Impact

Plugin scripts `precommit.sh`, `background-gate.sh`, `gate-lib.sh`; the
`pre-commit` git hook; the lane protocol skill. Expected saving, lanes: of the 3.5
runs per Lagrange lane, one stays, 2.5 go (about 13 of 19 gate minutes, 30
of 43 gate hours a week); Axonn 4.6 to 1 (about 11 of 14 minutes, 10.7 of
13.7 hours). Less breakage is caught per task, so a task's mistake lives
until the end of the lane; that is the owner's trade.

Expected saving, loop runs, assuming one final run and half a rerun per run
(reds fall as one fix turn clears the batch): Lagrange 3.7 to 1.5 runs, about
20 of 34 gate minutes per run and about 65 of 108.7 gate hours a week; Axonn
7.6 to 1.5 runs, about 3 of 17 minutes (most Axonn runs hit warm caches, median
9 s) and about 12 of 16 hours. An estimate from the counts, not a measurement
of the new behaviour.
