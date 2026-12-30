## Context

`land-every-lane-through-one-queue` (`coding-loop/FR-155`) gives
one lander per repository that lands entries FIFO, each by the six steps
of the lane landing, taking its finish gate through `testing/FR-935`.
The queue keeps a failed entry and skips it until its head changes
(`coding-loop/FR-10394`); "returned" names that state here.
`schedule-gate-work-by-measured-cost` (`testing/FR-1221`) lets the queue
prove up to `k` heads in one prepush and bisect on red.
`queue-heavy-runs-and-wait-on-them-by-id` orders heavy waiters
(`testing/FR-1239`), `bind-prepush-seats-and-supersede-older-proofs`
supersedes a running older proof (`deployment/FR-318`), and
`block-the-next-landing-on-a-red-full-run` stops the lander on a red
trunk (`gates/FR-011`). None of them says that a lane skips its own full
run, what runs before the heavy seat, or how `k` follows measurement.

### Measurements

MEASURED 2026-11-15 on dev1 (last 40 runs of `lagrange-prepush`): 14
green, mean 34 min; 12 reds end in 1 to 8 min; 9 reds run 47 to 136 min
and hold about 775 of about 1360 seat-minutes (57%); load 70 to 100 on 16
cores. To be recorded in `docs/agents/measurements.md` by task 1.1.

Two inferences, not yet measured, that task 1.1 turns into numbers:

- The 12 short reds failed on a step the cheap tier will contain. Their
  cost is small (about 4 min each, under 4% of seat time); the cheap tier
  matters for them because it frees the seat, not because it saves time.
- The 9 long reds are the money. The cheap tier helps only for those
  whose failing step is cheap. Task 1.1 classifies each by failing step;
  a step that failed in two or more long reds and runs under 60 s is moved
  into the cheap list. What cannot be moved is caught by batching and
  bisection, which bounds a late red to one batch, not to every lane.

## Goals / Non-Goals

**Goals:** fewer heavy runs per landed lane (from about 2 to at most 1.2),
and a heavy seat spent on a late red only when no cheaper check could have
caught it. **Non-Goals:** see the proposal.

## Decisions

### D1. The queue proves the candidate, not the lane

For the next batch the lander builds a throwaway worktree on the current
base and merges the batch's entries in queue order. The heavy run is on
that merge tree. Its pass is recorded as a tree verdict (`testing/FR-1217`)
and the base moves by the compare-and-swap of `coding-loop/FR-032`. A lane
that is enqueued has no heavy run of its own: `lagrange-prepush BRANCH`
for a branch with a queued entry prints `queued for the landing proof` and
exits 0, unless `--solo` is given at enqueue. This is the bors rule
("the tested tree is the tree that lands") and removes the duplicate run
that makes full runs per landed lane about 2.

*Trade-off:* a lane's first heavy feedback now arrives after queue wait.
The cheap tier (D2) and the lane's own `mix precommit` give early feedback;
the queue returns the findings to the lane's report (`coding-loop/FR-153`).

### D2. A cheap tier on the light slots, before the seat

`cheap:` in `.gatehouse.exs` lists named checks with a cap in seconds.
Default: format check, compile with warnings as errors, `openspec check`,
the contract and read-only gates (`testing/FR-1115` to `FR-1117`). The
lander runs them for each entry in parallel on the light slots
(`testing/FR-1208`) in a throwaway worktree of the entry merged onto the
base, so a stale base is found here. A red returns the entry at once with
the check and its first finding; a pass is a cheap-tier verdict keyed by
the merge tree and valid until the base moves under that entry's file
set. A check over its cap is `unchecked`, not red. The cheap tier of
entry N+1 overlaps the heavy run of batch N; it uses only light slots, so
it takes no heavy seat. Not speculative parallel heavy runs (Zuul's
pipeline): the host is CPU-bound.

### D3. Batch, merge, bisect

The lander takes up to K ready entries (D4) in priority order (D6) that
passed the cheap tier. It reuses the conflict forecast of
`coding-loop/FR-357`: an entry that conflicts with another leaves the
batch and lands in the next one. On red it bisects as `testing/FR-1221`
says (first half, second half, down to one), reusing each half's pass by
tree, returns the culprit with the findings of the failing step, and lands
the entries that prove green. The number of heavy runs in a batch of K
with one culprit is at most 1 + 2*ceil(log2 K).

### D4. K follows the measured red rate

Input: p, the red rate of the heavy tier per entry. p = entries returned
by a heavy run divided by entries that took a heavy seat, over the last 50
entries that took one. Cheap-tier returns are excluded (they never reach
the seat); a bisected-clear entry counts as green; an entry returned for a
conflict counts for neither. Fewer than 10 entries in the window: K = 1.

Cost model for a batch of K entries, assuming independent entries with red
probability p, and bisection that costs two runs per level per culprit,
bounded by proving every entry alone (2K - 1 runs):

- q(K) = (1 - p)^K, the chance a batch is green
- c(K) = K * p / (1 - q(K)), expected culprits given a red batch
- redruns(K) = min(2K - 1, 1 + 2 * c(K) * log2(K))
- runs(K) = q(K) + (1 - q(K)) * redruns(K), expected heavy runs per batch
- cost(K) = runs(K) / (K * (1 - p)), expected heavy runs per landed entry

K is the integer in 1 to 8 with the least cost(K), ties to the smaller K,
and never more than the ready entries. Computed by hand (a test
recomputes them): p = 0.3 gives cost 1.43 at K=1 and 1.44 at K=2, so K = 1;
p = 0.2 gives K = 2 (1.075 against 1.25 at K=1); p = 0.1 gives K = 3 or 4
(about 0.72 against 1.11 at K=1); p = 0.05 gives K = 7 (0.445 against
0.474 at K=4). So the threshold of 0.3 falls out of the model, it is not a
constant. The
inputs, p, the window size and K are printed by `mix gatehouse.land
stats` with the metrics. On the dev1 sample, 9 of 23 entries that reached
the heavy tier ended red (39%), so K = 1 until the cheap tier and D1 lower
p; that is the intended order.

*Alternative:* a fixed K. Rejected: at p = 0.4 K = 4 costs more heavy runs
per landed entry than K = 1, and at p = 0.05 K = 1 wastes the host.

### D5. Supersede in place

`enqueue` for a branch already queued replaces the entry's head sha and
drops its cheap-tier verdict, keeping its sequence number (the place
rule of `coding-loop/FR-155/S5`). If the entry is in a batch that has not
started its heavy run, it leaves the batch and the batch is rebuilt. If
the batch is running, the run finishes (other entries ride on it), the old
sha's outcome is discarded for that lane, and the new sha stays queued
with its old sequence number. A proof run is never cancelled for a
superseded entry in a batch of more than one; a batch of one is cancelled
as `deployment/FR-318` does.

### D6. Order: gate fixes, then dependencies, then FIFO

Rank per ready entry: (0) an entry declared `--fixes HEAD`
(`gates/FR-011`) or whose changed paths are only gate files (the gate
files listed by `.gatehouse.exs`); (1) an entry whose change is named in
`depends_on` of the change of another queued entry, most transitive
dependents first; (2) the rest. Ties go FIFO. A rank-0 entry lands alone
(K = 1) so the fix proves fast. A dependency always lands before or with
its dependent, merged first in the batch. Aging: an entry passed over by
3 batches is ranked 0 for the next, so a rank-1 stream cannot starve it.

### Relation to approved text

Approved text is not edited here. `testing/FR-1221`'s last sentence
(k from the red rate of the last 50 graded `handback` verdicts, 8 with no
red, 1 above 0.3) is replaced for the lander by D4. The orchestrator
amends `schedule-gate-work-by-measured-cost` by its amendment route, or
this change's `FR-457` is the superseding text; see the open questions.

## Reuse record

- `coding-loop/FR-155` queue, lock, steps; `Gatehouse.OpenSpec.Land`.
- `testing/FR-1221` batching and bisection (extended, not duplicated),
  `testing/FR-1217` tree verdicts, `testing/FR-935` and the heavy queue of
  `testing/FR-1239` for the seat, `testing/FR-1208` light slots.
- `coding-loop/FR-357` conflict forecast; `gates/FR-011` red block;
  `deployment/FR-318` supersede semantics.
- Rejected: GitHub merge queue (local, owner pushes by hand); speculative
  parallel batches (CPU-bound host); a new verdict store.

## Enforcement

Tests in `gatehouse_openspec` over a fixture repository with linked
worktrees and a step-runner seam (as `land-every-lane-through-one-queue`
D3 uses) whose heavy step is scripted green or red per entry and counts
runs. The cost formula is a pure function tested against the table above.

## Risks / Trade-offs

- [A batch hides a semantic conflict between two green lanes] the batch
  run is on the merged tree, which is what D1 is for; a red names the batch
  and bisection names the pair's later member.
- [Independence assumed by D4] entries of one change are correlated; the
  model then over-batches, and the measured p moves K back down within 50
  entries. Window and bound 8 limit the damage.
- [A lane never proved alone reaches the queue red] it costs one cheap tier
  and at most one heavy slot share; before this change it cost one solo
  run. `--solo` stays for a lane the person wants proven first.
- [Aging contradicts priority] bounded at 3 batches by D6.

## Migration Plan

Cost function and `stats`, then proof of the merge and the solo skip, then
the cheap tier, then batching, supersede and order. Until D1 lands,
`lagrange-prepush` for a lane behaves as today. Re-measure after 20
landed lanes.

## Open Questions

Q1. Home: a new change or an amendment to
`schedule-gate-work-by-measured-cost`. Pick: this new change; that one
is approved and its testing requirement stays the general rule.
Q2. Who edits `testing/FR-1221`'s k sentence. Pick: orchestrator amends it
to read "k per `coding-loop/FR-457` for the lander".
Q3. Should the solo run be skipped by default or only on `enqueue
--skip-solo`. Pick: by default; `--solo` opts back in.
Q4. Bisection with suspects (order the halves by which entry touches the
files of the failing test closure). Pick: leave out; revisit after the
re-measure shows how many bisection runs a red costs.
