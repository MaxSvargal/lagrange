## Why

The loop pulls feature work as fast as drafts are approved, and nothing
sets aside lanes for the work that keeps the platform able to take more.
MEASURED 2026-11-07, by counting `openspec/changes` on the base of this
change (`cc62badff`) and by `mix gatehouse.limits`:

- 137 open changes. 74 of them are untouched: no task ticked. 21 are
  drafts, 52 are approved and wait for a lane, 1 is marked in progress.
  Each carries a proposal, a design and often a contract that the specs
  it names will outgrow before a lane reaches it.
- 14 changes had every task ticked and were not archived. The archive
  is a separate step nobody owns, so their deltas were missing from the
  living specs the next change reads. The lane that drafted this change
  archived nine of the 14; five stay open for reasons the change that
  archives them settles (design D8).
- 18 packages over their complexity ceiling by the orchestrator's count,
  16 by `mix gatehouse.limits` on this tree (the report of this change
  fixes one definition, design D6). `lagrange_loop` is one: `Watch` is 499
  lines and `Watch.decide/2` is 72.
- Test speed, flakes and gate false positives each have an open change
  (`speed-up-the-dev-loop`, `prevent-flaky-tests-at-the-platform`,
  `pay-down-the-warnings-main-carries`), and the watch orders starts by
  `priority:` and change id only (`coding-loop/FR-016`), so none of them
  is ahead of a feature change unless a person sets it by hand.

The loop has one brake of this kind already: past `followups_max` open
follow-up drafts, it starts only follow-ups (`coding-loop/FR-041`). It
has none for the pile that people draft, and no share of lanes for
the work that is not a feature.

## Evidence

Measured by the orchestrator on 2026-12-06: Lagrange holds 852 open
changes (750 approved, 60 draft, 42 in progress), 813 with open tasks and
28 with every task ticked and not archived; 21 archive commits landed in
the last 24 hours. Near-duplicates are open side by side, for example
`bound-every-gate-wait` and `bound-every-gate-wait-and-say-why`. The
report of duplicates, the archive of ticked changes and the cap on new
drafts are the draft `keep-the-change-backlog-in-hand`.

## What Changes

- **A ceiling on untouched changes (`verification/FR-1151`).** `mix
  gatehouse.openspec.backlog` counts the open changes, the untouched
  ones and the ones with every task ticked, and prints them beside a
  ceiling kept in `ops/baselines/untouched_changes.ceiling`. The file is
  a scalar ceiling like the others: `--write` only lowers it, and a
  raise is refused by the existing bookkeeping check unless the row ends
  `# change: <id>`.
- **The watch holds new feature starts above the ceiling
  (`coding-loop/FR-210`).** While the untouched count is above the
  ceiling, the watch starts no feature change that has no ticked task. It
  starts hardening changes and features already begun. A person's `run`
  is never held. A hold that leaves no hardening change to start puts one
  item in the person's inbox, so it never waits unseen.
- **A lane has a kind (`verification/FR-1152`, `coding-loop/FR-211`).**
  A change's `lane_kind:` is `feature` (the default) or `hardening`,
  read from its metadata. Hardening is complexity, test speed, flakes,
  archive and false positives of the gates. The status check reports any
  other value.
- **A share of lanes goes to hardening (`coding-loop/FR-211`).** `loop:
  [hardening_share: {1, 3}]` reserves one lane in three: each free slot
  takes a hardening change while the hardening lanes are below the share
  of the lanes there would be after it. A slot with no startable change of
  the due kind falls to the other kind, so capacity never idles.
- **The weekly report shows the counts (`verification/FR-1153`).** `mix
  gatehouse.metrics` gains a backlog block: open, untouched against the
  ceiling, done and not archived, packages over a complexity row, and
  lanes started by kind against the share.

## Non-Goals

- Archiving. `land-every-lane-through-one-queue` archives on landing and
  sweeps with `--archive-done` (`coding-loop/FR-157`). This change only
  counts what that sweep leaves and files archive changes as hardening.
- Choosing what the loop pays or paces (`coding-loop/FR-060` to
  `FR-069`). The share applies to whatever number of lanes the
  controller sets.
- Deciding which draft to withdraw. A person deletes or merges drafts;
  this change counts them and tells the person when the count holds
  feature work back.
- Blocking a person. The hold covers the watch's starts only; `mix
  lagrange.loop run CHANGE` starts the change at any count.
- Fixing the 18 packages, the flakes or the slow tests. Their changes
  exist and take `lane_kind: hardening` in their own edits.
- Failing a gate on a count. The ceiling reports (`testing/FR-059`); only
  the watch acts on it.

## Metric

- Untouched changes: 74 on 2026-11-07; target at or below the ceiling,
  and the ceiling lower each month. Counted by `mix gatehouse.openspec.backlog`.
- Changes with every task ticked and not archived: 14 on 2026-11-07,
  5 after this lane's nine archives; target 0, or each one carries a
  named blocker (design D8).
- Packages over a complexity row: 16 by `mix gatehouse.limits` on
  2026-11-07; target falling every four weeks.
- Share of lanes started as hardening, over four weeks: not recorded
  today, since no start event carries a kind; target at or above the
  configured share whenever hardening changes are startable. Read from
  the weekly report.

## Risks and decided questions

- **Q1. Which count the hold reads.** Decided (orchestrator, 2026-11-07,
  draft): every open change with no ticked task, drafts included, since a
  draft is the pile the person sees and the 74 above counts them. See
  design D1.
- **Q2. The hold can stall features.** Starting a feature is also what
  lowers the untouched count, so a hold lowers it only through hardening
  work, a withdrawn draft or a raised ceiling. Decided: the hold files one
  inbox item naming those three ways out (design D3).
- Risk: a feature drafted as `hardening` escapes the hold. A person
  approves every change, and `mix gatehouse.openspec.approve` prints the
  `lane_kind` it approves (design D6). The weekly report shows the share
  that ran as hardening, so a drift shows.
- Risk: one in three is a guess. The report decides whether it moves
  (design D9).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-210` and `coding-loop/FR-211`.
- `verification`: adds `verification/FR-1151` to `FR-1153`.

## Impact

- `packages/gatehouse_openspec`: new `Gatehouse.OpenSpec.Backlog` and `mix
  gatehouse.openspec.backlog`; `Gatehouse.OpenSpec.Roadmap` rows gain
  `lane_kind` and `ticked`; `Gatehouse.OpenSpec.Status` checks the key;
  `Gatehouse.OpenSpec.Metrics.Report` prints the backlog block;
  `Gatehouse.OpenSpec.Approve` prints the kind.
- `packages/lagrange_loop`: new `Lagrange.Loop.Lanes` (the hold and the
  share), called by `Lagrange.Loop.Watch.decide/2`; `Lagrange.Loop.Config`
  gains `hardening_share:`; the start event gains `lane_kind`; `status`
  prints the hold and the lanes by kind.
- `ops/baselines/untouched_changes.ceiling`: the ceiling, created by the
  first `--write` with the count of the day.
- `.gatehouse.exs`: none. The ceiling path is a code default. The nightly
  `ceilings` maintain step gains `mix gatehouse.openspec.backlog --write`
  through a patch a person applies, as `check-the-agent-docs-links` does.
- RESHER, Axonn and Reelsberry run the same watch. With no ceiling file
  the hold is off, and the share applies at once with `{1, 3}`;
  `hardening_share: {0, 3}` turns the reservation off.
