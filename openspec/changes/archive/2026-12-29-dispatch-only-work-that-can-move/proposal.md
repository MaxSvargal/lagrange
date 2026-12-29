## Why

Owner, 2026-12-19: "What else can we do to make our agents more efficient?" The audits of 2026-12-19 (`/home/gate/manual/review-1219/agents-cost.md`, `/home/gate/manual/review-1219/agents-quality.md`; `## Evidence` below) measured (F1 and F3 of the first, section 3 of the second), over the 7 days to 2026-12-19:

- 578 runner turns start "A person answered your ask"; 348 of them (60%) carry a canned answer: 171 "resume" with a base line, 33 "Resume now: the run ended", 80 "name the block in your closing note as `blocked` with kind ...", 64 "this is not a blocker: the runner's check judges the tree". The run idles a median 48 min (Lagrange) and 146 min (RESHER) before the answer.
- 221 of 365 blocked closing notes (61%) are `waits_on_task` (125) or `waits_on_change` (96): the task was dispatched before its prerequisite was on the base.
- 146 turns start "The task's check already passes with nothing failing".

## Evidence

- A stop note with no `blocked` parks with the ask `blocked: task ID: REASON` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `stopped/6`). `Lagrange.Loop.Settle` answers it only once the ask is 15 minutes old, through `Lagrange.Loop.Decide`, and the watch delivers the answer as "A person answered your ask".
- A run held on a wait holds its task only while the run row waits (`hold_parked/3`, `coding-loop/FR-10234`); once the run is withdrawn, the next loop dispatches the task again with nothing read from its last stop.
- `gate_run?/2` runs a task's own `Verify:` commands with no turn only for a `gate`-tier task (`coding-loop/FR-2158`).
- The loop store is not readable from a lane (no database role for the lane user), so the per-day counts of these asks are read from the transcripts above; the events this change adds make them countable on the store.

## What Changes

- **`coding-loop/FR-10400`: a task whose last stop waited on a task or a change still unmet at the base gets no turn.** Before the turns of a loop, the runner reads each picked task's last `held` verdict. Its `after:` or `change:` hold, met neither at the base nor on the branch head, skips the task with the reason, and later tasks wait as they do behind a held run.
- **`coding-loop/FR-10401`: a task whose own check already passes on the base is ticked from that check's output.** A task that names scenario ids, each cited by a tracked `_test.exs`, and carries its record (`Fault-injection:` and `Caught-by:`, or `{no-behavior: R}`) runs its `Verify:` commands as a `gate` task does: green ticks and commits it with the output in the closing note and no coder turn; red sends the coder the failing command and output.
- **`coding-loop/FR-10402`: a canned stop is answered in its session.** A partial stop whose note names no block gets, in the same session and before any ask opens, the line the settle pass would answer it with (not a blocker, a ticked prerequisite, over budget, name the block), recorded as a `settled` event with `in_session: true`. The same stop again parks as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10400, coding-loop/FR-10401, coding-loop/FR-10402 (added).

## Non-Goals

- The prerequisite reads of `wait-for-a-prerequisite-on-the-base-without-a-turn` (`coding-loop/FR-713`: `depends_on`, `{after: NAME#ID}`, approval on the base). This change reads only what a stop already named.
- The verify and triage turns of `check-a-task-is-ready-before-its-turn` (its tasks 2.1 and 3.1): FR-10401 ticks only what a deterministic check proves, and leaves the rest to them.
- The orphan resume of a dead run (`Lagrange.Loop.Reap.orphan_asks/1`): its process is gone, so no session is open to answer in.

## Metric

- `idle_round_trips_per_day`: `settled` events per day of the classes `not_a_blocker`, `unclassified`, `over_budget` and `waits_on_task` without `in_session`, against those with it. Baseline from the transcripts: 144 a week of the two canned block answers. Target: under 10% of them without `in_session` a week after landing.
- `skipped` events per day whose reason reads "as its last stop named", against blocked notes of kind `waits_on_task` and `waits_on_change` (221 a week).

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/blocked.ex` (`unmet/4`), `runner.ex` (`hold_waits/4`, `met?/2`, `settled_line/5`), `settle.ex` (`in_session/4`).
