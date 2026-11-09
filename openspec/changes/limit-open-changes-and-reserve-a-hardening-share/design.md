## Context

The watch decides starts in `Lagrange.Loop.Watch.decide/2`: it sorts the
approved, planned changes by `priority:` and id, then walks them against
the pause, the follow-up backlog (`followups_max`), the machine's limit,
exclusive changes and the locks of `coding-loop/FR-016`. Each guard is a
`cond` branch that puts the change in `waiting` with a reason `status`
prints. The roadmap rows it reads come from `Gatehouse.OpenSpec.Roadmap`.
This change adds two more guards of the same shape, a count-based hold and
a reserved share, and gives the weekly report (`verification/FR-1134`) the
counts that tell whether they work.

Measured on the base of this change, 2026-11-07: 137 open changes, 74
with no ticked task (21 drafts, 52 approved, 1 in progress), 14 with every
task ticked. `lagrange_loop` has `Lagrange.Loop.Watch` at 499 lines and
`decide/2` at 72, both over the package's complexity row.

## Goals / Non-Goals

**Goals:**
- The loop stops taking new feature work while the pile of untouched
  changes is above a ceiling that only falls.
- One lane in three, by default, goes to the work that keeps the
  platform able to take more.
- A person sees the counts weekly and sees at once when the hold holds.

**Non-Goals:**
- Archiving, pacing, or deciding what to withdraw (proposal).

## Decisions

### D1. Untouched means no ticked task, drafts included

A change is untouched when it is open (a folder of `openspec/changes/`
other than `archive/`) and its `tasks.md` holds no `- [x]` line, or it has
no `tasks.md`. Status does not matter. This is the count that gave 74 on
2026-11-07, and a draft is the pile a person sees when asked what is
waiting. Alternative: count approved changes only (rejected: 21 drafts
carry the same reading and planning cost, and a ceiling that ignores
them is met by leaving work unapproved).

### D2. The hold covers the watch, never a person

`coding-loop/FR-210` applies in the watch's start rule. `mix lagrange.loop
run CHANGE` prints the count and the ceiling and starts the change. This
is the user rule (`CLAUDE.md`): a defect the platform can tolerate is
recorded, not refused. A change that has a ticked task is not new work,
so it runs on; the hold stops only the pull of fresh feature changes.
Alternative: hold every feature start (rejected: it strands a change that
is half done).

### D3. A hold names its ways out and files one inbox item

Starting a feature is what lowers the untouched count, so a hold lowers
the count only through three things: a hardening change that is itself
untouched getting its first tick, a person withdrawing or merging drafts,
or a person raising the ceiling with a `# change:` tail. The watch records
one inbox item per hold (`coding-loop/FR-037`) when no hardening change
is startable, naming the count, the ceiling and those three ways, and
clears it when the hold ends. Without it the loop would wait on a number
nobody was told about. Alternative: expire the hold after a number of days
(rejected: a timer lets the pile grow again with nobody deciding).

### D4. The ceiling is an existing kind of file

`ops/baselines/untouched_changes.ceiling` holds one number, so
`bookkeeping: [kinds:]` already reads it as a scalar ceiling by the
`**/*.ceiling` glob and the last `ratchets:` row already gives it `ratchet:
:down`. The raise check already demands `# change: <id>` on a raise
(`bookkeeping.raises`, `raise decided`). So the rule "ratcheted down,
never raised without a change" needs no new check; `.gatehouse.exs` is
not edited. The path is a constant in `Gatehouse.OpenSpec.Backlog`, which
the watch and the report both call, and a new option would add a row to
the option ceilings for no consumer. A missing file means no ceiling. Alternative: a `loop:` key
holding the number (rejected: it would sit in a protected file and need a
second ratchet).

The first `--write` creates the file with the count of the day and `#
change: limit-open-changes-and-reserve-a-hardening-share`, which is not a
raise because the file did not exist.

### D5. The share is a quota over the lanes there would be

Per read, slots are filled in start order. A slot is due for hardening when
`hardening < n/d * (lanes + 1)`, with `lanes` the live code loops plus the
starts already chosen in this read, and `hardening` those among them whose
`lane_kind` is `hardening`. With `{1, 3}` an empty machine fills H, F, F,
H, F, F. A due slot takes the first startable hardening change, in
priority order; if there is none it takes the first startable feature
change. A slot not due does the reverse. A held feature (D2) leaves every
free slot to hardening. Alternative: pin one lane to hardening
(rejected: it idles when no hardening change is startable, and a machine
of one lane would be all hardening or none).

Rounding is exact: `n` and `d` are integers (`{1, 3}`), so the comparison
is `hardening * d < n * (lanes + 1)` with no float.

### D6. `lane_kind:` is a metadata key, read where `stream:` is read

`Gatehouse.OpenSpec.Roadmap` already reads `stream:` and `exclusive:`
from the metadata; it reads `lane_kind:` the same way, with `feature` as
the default, and counts the ticked tasks with `Gatehouse.OpenSpec.Tasks`.
The key is `lane_kind`, not `kind`, because a live loop already has a
`kind` (`code`, `plan`). A line (`coding-loop/FR-038`) is formed only of
changes of one lane kind, since a line is one lane. The status check
reports a value other than the two. `mix gatehouse.openspec.approve`
prints the kind of the change it approves, so the person who approves a
hardening change sees the claim. What counts as hardening is the approver's
judgment against the list in the proposal; no tool can decide it.

### D7. The logic lives in `Lagrange.Loop.Lanes`

`Watch` is over the 400-line row and `decide/2` over the 40-line row of
the package's `complexity.ceiling`. The hold and the quota are a pure
function in a new module, `Lanes.assign(ready, ctx)`, which `decide/2` calls
in place of its own ordering; the guards that stay in `decide/2` do not
grow. The change must leave `lagrange_loop`'s complexity counts equal or
lower.

### D8. Five finished changes are not archivable by count

This lane archived nine of the 14 finished changes. Five stay open, and
each has a blocker a person decides, which is why the report prints the
count and `mix gatehouse.openspec.backlog` names the blocker:
`configure-flows-as-rows-over-coded-steps` (ash_verify leaves one
criterion unmet), `hand-back-a-lane-after-a-trial-merge` (SCR-001 open,
dependencies not archived), `check-boundaries-without-recompiling-every-package`
(depends on an open change), `run-a-change-through-a-coding-loop` (SCR-002
has no decision) and `run-the-products-suites-in-the-canary` (SCR-001
proposed). The backlog command reuses `Gatehouse.OpenSpec.ArchiveReady`
for the reasons.

### D9. The report block, and what moves the numbers

`verification/FR-1153` adds a block to the weekly report. Lanes by kind
come from the start events (`lane_kind` in the event's data); the
`metrics_week` event keeps the block's figures, so a later week reads
the earlier ones from it. A week before this change has no figures and
prints `n/a`. "Packages over a complexity row" is the count of distinct
packages that `mix gatehouse.limits` lists under `complexity over its
rows` (16 on 2026-11-07; the orchestrator's earlier count of 18 used
another definition). The removal rule: if over four weeks the hardening
share started is at or above the share, hardening changes are startable
in at least half the reads, and the untouched count has not fallen, the
share is not what limits the count and the reservation should drop to
`{0, 3}` while the hold alone is kept.

## Reuse record

- `Lagrange.Loop.Watch.decide/2` and its `followups_max` guard
  (`coding-loop/FR-041`): the shape of the hold; `Lagrange.Loop.Inbox` and
  `coding-loop/FR-037`: the hold's item.
- `Gatehouse.OpenSpec.Roadmap` rows, `Tree`, `Tasks`, `Metadata`,
  `ArchiveReady`: counts, kinds and blockers.
- `Gatehouse.Bookkeeping` scalar ceilings, `ratchet: :down` and the
  `# change:` tail rule (`budget-the-ratchets-with-headroom`):
  the ceiling file; `Gatehouse.Limits`: the complexity count.
- `Gatehouse.OpenSpec.Metrics` and `Metrics.Report`
  (`report-cost-speed-and-quality-each-week`): the block, the thin-week
  rule and the `metrics_week` event.
- `coding-loop/FR-157` (`land-every-lane-through-one-queue`): the archive
  sweep. Not rebuilt; its changes are filed `lane_kind: hardening`.
- `coding-loop/FR-065` (`pace-the-loop-to-a-weekly-budget-and-tune-it-live`):
  the lane count the share applies to. Not changed.
- No new package, behaviour, dependency or `Application` env.

## Enforcement

The hold and the quota are checked at run time in the watch, with
scenarios keyed to their tests. The ceiling's ratchet is enforced by the
bookkeeping checks that already run in `mix precommit` and `mix prepush`.
The `lane_kind:` values are enforced by the status check in `mix
openspec.check`. The report never fails a gate (`verification/FR-1134`).

## Risks / Trade-offs

- [The hold stalls features for weeks] -> the inbox item of D3 and the
  report's backlog block; the person decides.
- [A feature is labelled hardening] -> D6: the approver sees the kind, the
  report shows the share.
- [The ceiling starts at today's count and so holds nothing back until it
  falls] -> the ceiling follows the count down on each `--write`, so the
  first drop sets a real limit; starting lower would hold features on day
  one, which only a person should choose by editing the file.
- [`Lanes` and `Watch` disagree on a line] -> D6: one lane kind per line,
  and the scenario of `coding-loop/FR-211/S6`.
