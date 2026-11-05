## Why

The orchestrator chooses models, lane counts, gate budgets and review
depth with no figure for what a landed task costs, how long it takes,
or how often it breaks the base. MEASURED 2026-11-06, by hand from the
catch ledger and git, because no command computes them:

- 72% of `precommit` heads and 61% of `prepush` heads passed their
  first run. A head is the unit only because the ledger has no lane;
  an amended commit makes a new head, so both figures run high.
- Lead time from a lane's first commit to its merge, 126 merges since
  2026-10-30: median 37 min, p90 376 min. It misses the time before the
  first commit.
- Reverts on `main`: 0. Escaped defects: unknown, because nothing ties
  a red base to the landing before it.
- Cost per landed task: unknown. The loop's `status` prints cost per
  class (`coding-loop/FR-166`, lane only) for loop runs; orchestrator
  and subagent spend, where most work happens today, is not counted
  anywhere.

`record-agent-work-in-one-event-shape` records the events and
`keep-one-flake-ledger-and-owned-quarantines` separates flakes from
failures. This change turns them into one weekly report with a
north-star, guardrails and ratcheted targets.

## What Changes

- **Outcomes per change and per lane.** Lead time, first-pass gate
  rate counted per attempt rather than per head, and rework: reverts,
  SCRs, repair rounds and returned landings (`verification/FR-1130`).
- **Escaped defects** attributed to the landing that introduced them:
  a blocking step that was green on the base and turns red after a
  landing, or a revert of a landing, with flakes and environment
  failures left out (`verification/FR-1131`).
- **Cost** per accepted landed task, per change and per task class, in
  tokens and list-price USD, subagents included and orchestrator spend
  shown as overhead (`verification/FR-1132`).
- **Waits, reliability and review quality** figures from the events:
  wait medians, person-item age, hand-back failures, resumes, nudges,
  questions under a never-ask brief, stalls, the confirmed share of
  review findings and the defects review missed that a later gate
  caught (`verification/FR-1133`).
- **`mix gatehouse.metrics`**, run weekly by the nightly rung and the
  orchestrator: the north-star (USD per accepted landed task, lead
  time), guardrails (escaped defects per 10 landings, flake rate),
  four-week trends against targets kept as ratchets in
  `ops/baselines/metrics.tsv`, and a data-quality line. It never fails
  a gate (`verification/FR-1134`).

## Non-Goals

- Recording events, ingesting transcripts or pricing tokens:
  `record-agent-work-in-one-event-shape`.
- The flake ledger and quarantine rules:
  `keep-one-flake-ledger-and-owned-quarantines`.
- Changing what the loop pays or paces (`coding-loop/FR-060` to
  `FR-069`) or how models are picked (`coding-loop/FR-164` to
  `FR-167`). This report gives them figures; it decides nothing.
- Blocking anything on a figure. A missed target is a line in the
  report and a person item, never a refused commit, push or landing.
- Per-person productivity figures. Actors are roles, not people.

## Metric

- North-star: list-price USD per accepted landed task, and median and
  p90 lead time per landed lane. Baseline: cost unknown; lead time 37
  and 376 minutes. Targets are set from the first four weeks, then
  ratchet.
- Guardrails: escaped defects per 10 landings (baseline unknown, 0
  reverts), flake rate per 100 test runs (baseline unknown).
- The report's own health: share of events with a lane and a known
  actor, shown on its data-quality line; target 95% and 95%.

## Risks and open questions

- **Q1. Where does lead time start?** Recommended: for a lane, at its
  `lane_started` event, else its first commit; for a change, at the
  commit that approved it. Both end at the landing merge on the base.
  The lane figure steers the orchestrator; the change figure steers
  the person.
- **Q2. What is an accepted task?** Recommended: a task ticked by a
  landing on the base, not reverted within 14 days, and, for a change
  with `blast_radius: critical`, accepted by the person in its review
  record (`coding-loop/FR-043`). Tasks landed in the last 14 days are
  shown as provisional.
- **Q3. Whose cost is overhead?** Recommended: orchestrator spend and
  any agent spend with no change go to an overhead line, spread evenly
  over the week's accepted tasks for the north-star and left out of
  per-change and per-class figures, which then compare like with like.
- **Q4. More than one landing between green and red.** Recommended:
  the defect is counted once in the total and listed as ambiguous with
  every candidate landing, attributed to none. Bisecting would run
  heavy gates for a report; `mix gatehouse.metrics --bisect` can be a
  later change if ambiguous defects are common.
- **Q5. Where targets live and who moves them.** Recommended:
  `ops/baselines/metrics.tsv` (metric, direction, target, owner
  change), with the ladder's ratchet rule (`gates/FR-006`, lane only):
  `--write` only tightens a target the last four weeks beat, and
  loosening one needs `--raise METRIC --change NAME`, which records
  the change that justifies it.
- **Q6. Several repositories.** Recommended: `--repo PATH`, repeatable,
  reading each checkout's own events and git, one column per
  repository and a total. RESHER and axonn adopt it by running it; no
  shared store.
- Risk: list-price USD overstates what a plan seat costs. The header
  says list price, and tokens are always shown beside USD.
- Risk: a small week makes ratios noisy. A figure over fewer than 5
  landings prints its count and no ratio, and a ratchet never moves on
  it.
- Risk: the lane-only changes this reads (`land-every-lane-through-one-queue`,
  `pick-the-model-and-effort-by-task-class`,
  `queue-every-persons-decision-in-one-place`) may land later. Each
  figure that needs one prints `n/a (needs <change>)` until then.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1130` to `verification/FR-1134`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Metrics` and `mix
  gatehouse.metrics` (new); reads the events file, git history of the
  base, change metadata, `tasks.md` and `scr/`.
- `ops/baselines/metrics.tsv` (new, tracked).
- `lagrange-orchestrator` skill: runs the report weekly and names any
  missed target in its plan. The nightly rung runs it with `--json`
  into the run's artifacts.
