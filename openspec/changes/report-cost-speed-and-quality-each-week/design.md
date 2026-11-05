## Context

MEASURED 2026-11-06 on the Lagrange checkout, by hand:

- Catch ledger runs, grouped by (time, gate, sha): `precommit` 1,945
  runs on 851 heads, 588 failed, 72% of heads green on their first run;
  `prepush` 316 runs on 204 heads, 99 failed, 61%.
- First-parent merges on `main` since 2026-10-30: 126. Lane first
  commit to merge: median 37 min, p90 376 min. Reverts: 0.
- `docs/agents/measurements.md` holds 9 MEASURED entries and is over
  its byte ceiling (3,852 against 3,326); `docs/measurements/2026.md`
  holds 6. Figures are prose, re-measured by hand each time.

The report reads only what `record-agent-work-in-one-event-shape` and
`keep-one-flake-ledger-and-owned-quarantines` write, plus git.

## Decisions

### D1. One module, pure over its inputs

`Gatehouse.OpenSpec.Metrics.week(inputs, window)` takes the parsed
events, the first-parent history of the base (sha, time, parents,
subject, files of `openspec/changes/*/tasks.md` changed), the change
metadata and the targets, and returns a report map. `mix
gatehouse.metrics` reads the inputs, calls it, and prints or writes
JSON. Every figure is a pure function of the inputs, so each scenario
is a fixture in and a map out; only the command test touches git.

### D2. Outcomes

- **Lead time** by proposal Q1.
- **Attempt.** For one lane and one gate, the `gate_run` events in
  time order are cut after each passing run; each piece is an attempt.
  First-pass rate = attempts of one run / attempts. An attempt whose
  failed runs are all followed by a `step_flake` for every failed step
  counts as first-pass in the adjusted rate; the raw rate is kept in
  JSON.
- **Rework** per lane and change: reverts of its merge on the base
  (subject `Revert "..."` naming the merge, or a revert trailer); files
  added under `openspec/changes/<change>/scr/`; `loop_repair` events;
  `land` events with state `returned`; and the extra runs of failed
  attempts.

### D3. Escaped defects

Per blocking step, the `gate_step` events on first-parent heads of the
base in commit order. A defect is a step that was `ok` at head `A` and
is `failed` at a later head `B` with no run between, excluding a
failure followed by a `step_flake`, an `environment` outcome, and a
test that was quarantined at `B`. The landings are the merges in
`A..B`; one merge takes the defect, more make it ambiguous (proposal
Q4). A revert of a merge on the base is a defect of that merge even
with no failed run. A defect found by the canary, the nightly rung or
`prepush` on the base counts the same.

### D4. Cost

A task is landed when a first-parent commit on the base turns its
checkbox in `tasks.md` from `[ ]` to `[x]`, and accepted by proposal
Q2. Its cost is the sum of `agent_usage` and `loop_turn` tokens and USD
whose change and task match. The task's class is its `{class: ...}`
marker (`coding-loop/FR-164`, lane only), else `unclassed`. The
north-star:

```
(all usage USD in the window, overhead included)
  / (accepted tasks landed in the window)
```

USD with any unpriced usage prints as `>= <sum> (<n> unpriced)`.

### D5. Waits, reliability, review

- `wait` events by `on`: count, median, p90. Person items: open count
  and the age of the oldest, from `person_item` events.
- `agent_reliability` per lane and per actor: sums of
  `handback_failed`, `resumes`, `nudges`, `questions` where `never_ask`,
  and `stalls`, and each per 10 agents.
- Review: confirmed share = confirmed / (confirmed + dismissed); missed
  = a lane whose `review_finding` set had no blocking finding and whose
  next `gate_run` or landing failed, plus escaped defects attributed to
  a landing with a review record.

### D6. The weekly report and its targets

Default window: the last full ISO week, with the three before it for
trends. Before computing, the command runs `mix gatehouse.sessions
ingest` and `mix gatehouse.events compact` unless `--no-ingest`. The
shape, with illustrative figures:

```
Week 2026-W45, list-price USD, 3 repositories
North-star  USD per accepted task  4.10   target 5.00  ok
            lead time median/p90   41/310 target 60/400  ok
Guardrails  escaped per 10 landings 0.8   target 1.0  ok
            flakes per 100 runs     0.4   target 0.3  MISSED
Trends      W42 W43 W44 W45 per figure
Waits / Reliability / Review / Rework tables
Data        events 61,204; lane known 96%; actor inferred 3%;
            imported 64,018; excluded 2; test rows skipped 1,120;
            sessions unparsed 0; unpriced usage 0
```

`ops/baselines/metrics.tsv`, tab-separated: metric, direction, target,
owner. `--write`
replaces a target with the four-week worst value when that is better
than the target, never worse; `--raise METRIC VALUE --change NAME`
loosens one and writes the change in the owner column. A missed target
prints `MISSED` and the command exits 0; the orchestrator turns a
missed target into a person item or a lane. The command appends a
`metrics_week` event with the computed figures so trends survive
compaction of the raw events.

## Reuse record

- `Gatehouse.Events` readers, exclusions and test filtering
  (`record-agent-work-in-one-event-shape`).
- `Gatehouse.OpenSpec.Metadata`: blast radius and status of a change.
- `Gatehouse.OpenSpec.Tasks`: task lines and checkboxes.
- `Gatehouse.Report`: the window option and the table printer.
- The ladder's ratchet rule and `--write` (`gates/FR-006`, lane only):
  the same rule for a second file, not a second implementation once
  the ladder lands; until then the rule lives here and the ladder
  change reuses it.
- `review-and-land-a-finished-change`'s review record for acceptance.
- Considered: computing figures in the orchestrator skill from shell
  commands (rejected: untested arithmetic in prose); a spreadsheet
  export only (rejected: no ratchet, no gate on the definitions).

## Enforcement

The scenarios of `verification/FR-1130` to `FR-1134` in
`gatehouse_openspec`'s suite: fixture event lists and fixture histories
for D1's pure function, and one command test over a fixture repository
the test builds with git.

## Risks / Trade-offs

- **Definitions are policy.** Each one is a requirement with a
  scenario, so changing what counts as a defect or an accepted task is
  a change with a review, not an edit to a script.
- **Attribution by merge assumes landings are merges.** A fast-forward
  landing is attributed by the lane commits in `A..B`; a direct commit
  on the base is attributed to itself with lane `main`.

## Open Questions

The proposal's Q1 to Q6, each with a recommended answer.
