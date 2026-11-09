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

- **Lead time** by D7.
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
`A..B`; one merge takes the defect, more make it ambiguous
(D10). A revert of a merge on the base is a defect of that merge even
with no failed run. A defect found by the canary, the nightly rung or
`prepush` on the base counts the same.

### D4. Cost

A task is landed when a first-parent commit on the base turns its
checkbox in `tasks.md` from `[ ]` to `[x]`, and accepted by D8. Its cost is the sum of `agent_usage` and `loop_turn` tokens and USD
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

### D7. Lead time: lane from its start, change from its approval

Decided (orchestrator, 2026-11-06). A lane's lead time runs from its
`lane_started` event, else its first commit, to its landing merge; a
change's from the commit that set it `approved` to the landing that
ticked its last task in the window. Rationale: the lane figure is what
the orchestrator controls (lane size, model, waits); the change figure
is what the person feels, approval to delivery. The first-commit
fallback keeps lanes started before `lane.new` wrote `lane.json` measurable,
and undercounts them only by the time before that commit, as the
hand-measured baseline does.

### D8. Accepted means landed, kept and, when critical, accepted

Decided (orchestrator, 2026-11-06). A task is accepted when a landing
ticks it, the landing is not reverted within 14 days, and, for a change
with `blast_radius: critical`, the person accepted it in the review
record (`coding-loop/FR-043`). Tasks landed in the last 14 days are
shown as provisional. Rationale: cost per landed task would reward
landing work that is then reverted; 14 days covers the nightly and
canary rungs and a week of use; critical work is not done until the
person says so, which `review-and-land-a-finished-change` already
records.

### D9. Overhead is shown, and spread only for the north-star

Decided (orchestrator, 2026-11-06). Spend with no change and all
orchestrator spend form an overhead line. The north-star divides the
whole spend, overhead included, by accepted tasks; per-change and
per-class figures leave overhead out. Rationale: the north-star must
not look cheaper because coordination is not attributed, while class
comparisons must compare work with work.

### D10. Several landings between green and red: one ambiguous defect

Decided (orchestrator, 2026-11-06). The defect counts once in the
total, is attributed to no landing, and is listed with every candidate.
Rationale: splitting it would blame landings that may be innocent;
bisecting would run heavy gates for a report. If ambiguous defects
become common, a `--bisect` option is a later change.

### D11. Targets ratchet; only a named change loosens one

Decided (orchestrator, 2026-11-06). `--write` moves a target only to
the worst of the last four weeks, and only when that is stricter;
`--raise METRIC VALUE --change NAME` is the one way to loosen, and the
change is written in the owner column. Rationale: the ladder's ratchet
rule (`gates/FR-014`) for the same reason: a target drifts only down,
and a looser one names the work that justifies it, so the report never
quietly lowers its own bar.

### D12. Several repositories by flag, no shared store

Decided (orchestrator, 2026-11-06). `--repo PATH` repeats; each
checkout's own events and git are read, one column per checkout and a
total. Rationale: each checkout already holds its events under its
common git directory; a shared store would need a writer across
repositories and a place outside all of them.

## Reuse record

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

## Implementation decisions

Recorded by the implementing lane on 2026-11-06, best practice where the
artifacts left a choice:

- **Inputs.** `Metrics.week/2` takes the decoded events, test and
  excluded rows included, so the data line can count them; every figure
  reads only the others. `Metrics.History.read/3` reads the first-parent
  history in three `git log` calls (headers; `tasks.md` and
  `.openspec.yaml` hunks; added files under `openspec/changes`) plus one
  per merge for its lane's first commit, limited by `since:`.
- **A landing** is a first-parent merge, or a direct commit that ticks a
  task; a revert is not one. A merge's lane is the branch its subject
  names (`Merge lane/x: ...` or `Merge branch 'lane/x'`).
- **A tick** is a `[ ]` or `[~]` task line removed and the same id added
  `[x]` in one commit's diff against its first parent, with renames
  detected, so archiving a change ticks nothing. An approval is an added
  `status: approved` line in the change's `.openspec.yaml`.
- **A `step_flake` clears** the latest earlier failed run of the same
  lane and gate that failed its step, in file order; an attempt is
  first-pass after flakes when every failed run in it is cleared for
  every step it failed. The writer (`keep-one-flake-ledger-and-owned-quarantines`)
  puts `gate` and `step` in `data`.
- **An unfinished attempt**, failures with no passing run yet in the
  window, is an attempt and not a first pass.
- **Rework reverts** count every revert in the history read that names
  a landing of the window, so a revert after the window still counts.
- **Defects match heads by full sha.** A `gate_step` belongs to a base
  head when its envelope `sha` is that commit; runs on other heads are
  ignored. A step with no passing run before its failure is no defect.
- **Excused failures** are not runs for the chain: a failure a
  `step_flake` clears, one whose `status` or `outcome` is
  `environment`, and one whose `data.tests` all hold a `quarantined`
  event with an expiry on or after the failing head's date.
- **No landing between the heads**, only direct commits, makes those
  commits the candidates, each with lane null.
- **A revert** is a defect of the commit it names, dated by the revert.
- **Spend windows.** A task's cost is all its non-overhead spend up to
  the window's end, since its work may start weeks before it lands; the
  per-change, per-class, overhead and north-star figures take only the
  window's spend. A class covers spend that names a task; spend that
  names a change and no task counts toward the change only.
- **Person acceptance** of a critical change is read from the
  `loop-review` git note on the landing (`coding-loop/FR-043`): a line
  starting `accept` that names `person`. No note means not accepted.

- **Waits** are grouped by `data.on` and read `data.ms`; median and
  p90 interpolate between ranks, as the lead times do.
- **Person items** take each item's last `person_item` state up to the
  window's end, whenever it was opened; the oldest open one is aged in
  whole days from its last `opened` to the window's end.
- **Reliability** takes each agent's latest `agent_reliability` in the
  window (highest `seen`, then file order), since the summary is
  cumulative, and sums those per lane and per actor with the agent
  count; the report divides per 10 agents.
- **Review events.** Until the review writer lands, a finding is a
  `review_finding` event with `data.finding` and `data.blocking`
  (boolean), or a `review` event with `data.blocking` as a count; a
  disposition is a `review_disposition` event with `data.finding` and
  `data.disposition` `confirmed` or `dismissed`, the last one winning.
  The share is nil when nothing is disposed. A lane misses when none of
  its review events blocks and the first `gate_run` or `land` of the
  lane after its last review event failed or was returned; escaped
  defects attributed to a landing of a reviewed lane add to the misses.

- **Thin weeks.** The figures that divide by or rank landings (USD per
  accepted task, lead time median and p90, escaped per 10 landings)
  print `N landings` and carry no value under 5 landings; `--write`
  moves a target only when all four weeks have a value, so a thin week
  never moves one.
- **Several repositories.** Each checkout's figures are computed on its
  own history and events; the total column sums landings, accepted
  tasks, spend and defects and pools the lane lead times, then derives
  the ratios from those sums. Targets are checked against the total.
- **The tables** (lanes, waits, person items, reliability, review,
  cost, escaped defects) print per checkout for the report's week.
- **Flakes per 100 test runs** prints `n/a` until a test-run count is
  recorded (`split-the-testing-capability`); `sessions unparsed` prints
  `n/a` until the sessions reader counts what it skips.
- **The data line** counts the week's rows: test rows, rows an
  `exclude` names, and of the rest the share with a lane, the share
  with `ctx` `inferred`, the imported ones and the `agent_usage` rows
  without a price.
- **`metrics_week`** holds the headline figures (week, landings,
  accepted, defects, USD, unpriced and each metric's value, nil when
  thin), not the tables: an event line is capped at 4096 bytes. Trends
  are recomputed from the raw events, which compaction keeps for 180
  days, well past the four weeks shown.
- **`--targets PATH`** names another targets file; the default is
  `ops/baselines/metrics.tsv` under the root. `--raise` sets the value
  it is given for the named change, and refuses a metric with no row.

- **Skill version.** The shipped skills carry no version field; they
  ship with `gatehouse_openspec`, so its CHANGELOG entry records the
  orchestrator's weekly step.

## Open Questions

None.
