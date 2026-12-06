## Context

A red train of several entries costs a gate per half today, though the gate already reruns each failed test alone and
Gatehouse can say which changed files select a test. The orchestrator's stopgap carries the ejection already
(`~dev1/lanes/culprit-1127-work/trainq-next4.sh`). The owner decided on 2026-11-27 that there is no full run per landing
and that splitting a train is only the fallback (proposal.md, Why).

## Goals / Non-Goals

Goals: name the culprit entry of a red train, and the culprit commit of a red night, from the failing tests, with the
halves as the fallback; make the selection's recall a measured number with a closure fix for each miss. Non-goals: a
full run per landing, changing the closure itself (the fixes are driven by the miss rows, one change each), a
`test:` route (used when it exists, the fallback when it does not).

## Targets

| Figure | Baseline | Target | How measured |
|---|---|---|---|
| Minutes to land 7 green of 8 entries, one red, trains of 3 (sandbox, 1 s per minute) | 141 with the trainpipe behaviours | 91 or less | the culprit-1127 sandbox `timing-cp`, then the land log over 7 live days |
| Gates for the same | 7 (173 gate minutes) | 4 (101 gate minutes) | same |
| Time to name the culprit entry | 86 and 207 min (halves, train56 and train62) | 5 min on 130 | the closure measurement |
| Selection recall over 30 days | not counted | 99 % or more | `coding-loop/FR-1588` rows |
| Days to answer a miss row | not counted | 2 or less | the record's answer column |

The targets are the person's to set when approving.

## Decisions

### D1. The selection per entry, not per commit

The closure is asked per entry, because an entry is the unit the lander holds. One compile of the merged tree in a
scratch worktree seeds every later selection (the first took 206 to 225 s, later ones 13 to 17 s). The scratch worktree
sits on the host that forms trains, never on the gate host, and runs no test.

### D2. Ambiguity is decided by running, not by guessing

Two hits or none are decided by focused runs of only the failing tests; a candidate red alone is the culprit. When all
are green alone, the later entry in queue order is held, as merge queues do. Anything that cannot judge returns to the
bisection, so the change never holds an entry on a guess.

### D3. The nightly search runs over landings, not commits

The first-parent walk from `green` to the tip has one commit per landing. A bisection over it needs about log2(n)
focused runs. A test green on every commit is flaky by the definition of `testing/FR-1006`.

### D4. Misses are the product of a no-full-run policy

Without a full run per landing, the only evidence that the selection is wrong is a red found later: by a focused
ejection, an interaction ejection, or a nightly red. Each is a row in one record, and the recall figure is the share of
attributed failing tests that the closure did not hold. The closure fix is a separate small change per miss
(runtime inputs: config, migrations, `priv`, test support, the DSL), so each nightly red the selection missed makes the
next landing's selection better.

## Risks / Trade-offs

- A global file in an entry's diff (a migration, `mix.exs`, config) selects every test, so that entry always hits; two
  such entries make the closure ambiguous and cost focused runs.
- A test reading something the closure does not know misses the culprit; the focused run decides and the row records
  the miss.
- 20 minutes of search with no train forming is a delay for the queue; at the measured 4 minutes it is smaller than one
  gate. A person may lower `culprit_wait`.
- With no per-landing full run, a miss that no focused or nightly run catches stays unseen until the next night.

## Open Questions

- Whether an `interaction` hold should wait for a second red before it is final (recommended: no, the held entry may
  be re-enqueued with a new head at once).
- Whether the nightly search should also run in the idle time of the check host (recommended: yes, once the `test:`
  route exists).

## Evidence

MEASURED 2026-11-27 by lane culprit-1127 (report `~dev1/lanes/culprit-1127.md`, files in
`~dev1/lanes/culprit-1127-work/`), from the stopgap events and gate logs since 2026-11-26 (copies in
`~dev1/lanes/trainpipe-1127-work/evcopy/events.log`):

| Fact | Value |
|---|---|
| Reds of a Lagrange train of more than one entry with a gate log | 7; 2 had tests that failed alone (train56-1126, train62-1126), 5 failed in steps with no test rerun |
| Closure on train62-1126 | supersede-1126 hit; archdrafts-1126 selected 42 of 2069 tests, not the failing one; 239 s (206 s and 13 s); the bisection later held supersede-1126 |
| Closure on train56-1126 | livefix8-1126 hit both tests (a migration, a global file: 2067 of 2067 tests); greenfix-1126 selected 4, neither; 257 s (225 s and 17 s); the bisection later held livefix8-1126 |
| Cost of the bisection | train56: red 12:59Z, innocent entry landed 14:25Z (86 min), train58 66 min gate to prove livefix8 red; train62: red 17:09Z, landed 20:36Z (207 min), train63 105 min gate to prove supersede red |
| Sandbox totals (`suite4/timing-cp.totals`) | trainpipe behaviours 141 min, 7 gates, 173 gate min; closure 91 min, 4 gates, 101 gate min; closure ambiguous plus focused 112 min, 4 gates, 3 focused runs; halves plus the closure step 145 min, 7 gates |
| Selection misses | 0 for 3 failing tests; too few to set the target from data |

Measurement files: `~dev1/lanes/culprit-1127-work/measure/train62/{times,hits}` and
`measure/train56/{times,hits}` (scratch worktrees from `~/lanes/lagrange-base`, build seeded from `~/prepush/lagrange`,
nice -n 10, +S 2); sandbox timing `~dev1/lanes/culprit-1127-work/suite4/timing-cp.log` and `timing-cp.totals`; the
`test:` route is ASSUMED at 10 min per focused run, it is not on 178 yet.

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206): of
the gate time of 2026-12-05, 77% ended not green, and `red_agent` held 13.7
hours. The owner asked the same day for main to stay green: affected tests
in the merge, the full suite after, an automatic bisection to the culprit
and a loop fix item on red. This change and `block-the-next-landing-on-a-red-full-run`
cover all four; the repair item of `deployment/FR-1585` is the loop fix
task. The landing it names carries one `Task:` trailer per task, so the item
can name the culprit task without a new search.

## Decisions Log

- 2026-11-27, owner (translated): "Do we really need a FULL run, or should the system find the affected tests
  correctly, with full runs once a day?" Decided: no full run per landing; the nightly full run
  (`lagrange-green-full.timer`, 03:00 MSK) plus idle-time runs on the check host; selection recall is measured
  (`coding-loop/FR-1588`) and each nightly red the selection missed becomes a closure rule fix (runtime inputs: config,
  migrations, `priv`, test support, DSL).
- 2026-11-27, owner (translated): "Maybe there is no point splitting the train; find the specific change and commit."
  Decided: culprit ejection first (`coding-loop/FR-1586`, `coding-loop/FR-1587`), halves only as the fallback, and a
  nightly culprit search over commits with only the failing tests (`deployment/FR-1585`).
