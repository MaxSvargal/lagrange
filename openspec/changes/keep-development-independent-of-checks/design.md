## Context

Development and checks are two pipelines that meet only at the landing queue. The development pipeline takes a
startable change into a free slot, codes, hands back and enqueues; the check pipeline proves and lands what is queued
and turns reds into repair tasks (`keep-checks-from-holding-anyone`). Nothing in the development pipeline reads a
check's state except a repair task it is handed.

`keep-coding-while-the-train-proves` built the seam on the loop's side (enqueue and end, `FR-556`; repair run,
`FR-557`; stack on a queued dependency, `FR-558`; no hold from a blocked lander, `FR-559`). This change closes what is
left: when the slot is refilled, what counts as a dependency to stack on, what happens to a stack later, and what a
session's own death costs.

## Goals / Non-Goals

- Goal: zero slot time between a hand-back and the next start while a change is startable.
- Goal: no change waits for a check of another change.
- Non-goal: deciding which change goes first (`coding-loop/FR-492`), or the load and account rule
  (`start-work-by-server-load-only`).

## Decisions

### D1. The start pass runs on a loop's end

The watch already runs a start pass per tick. A loop's end event (`queued`, `converged`, `parked`, `failed`, a
session lost) calls the same pass at once, serialised by the watch's lock; a pass already running absorbs it. No new
timer, no new process.

### D2. Met for a start is wider than met for a landing

`DependencyMet.verdicts/3` keeps its meaning for landing order. A new start verdict `{:stack, heads}` is returned for a
dependency that is not met but has a pushed branch whose newest loop or lane ended with a hand-back (any outcome but a
dropped change). The watch cuts the dependent from the merge of those heads onto the base, as
`cut_from_dependency/3` of `FR-558` does for a queued entry, and records `stacked_on: [{change, head}]` on the run.

### D3. Forward on the dependency's next event

The runner subscribes to three events of a dependency it is stacked on: `landed` (merge the new base into the
dependent's branch; the merge is mechanical and needs no agent), `repaired` (merge the dependency's new head), and
`replaced` or `dropped` (re-cut: `git rebase --onto BASE OLD_DEP_HEAD`). A merge or rebase that conflicts becomes a
repair task at the head of the dependent's task list, with the conflicting paths; the dependent's slot never waits for
it, and its landing entry stays behind the dependency's (`coding-loop/FR-459`).

### D4. Each session in its own unit; a lost session is resumed

The launcher wraps every session in `systemd-run --user --collect --unit=<loop|lane>-NAME -p KillMode=process`. A
session whose stream ends without the hand-back line is `lost`: the watch resumes it on its session id once
(`--resume`), else restarts the change's next run on the same branch; neither spends the change's restart budget,
which counts only hand-backs that closed nothing for the change's own cause (`coding-loop/FR-442`).

## Risks / Trade-offs

- A red dependency carries its red into its dependents until it is repaired. Accepted: the dependent codes on, and
  D3 merges the repair in; the landing order keeps the dependent behind.
- A chain of stacks multiplies merges. Bounded by the landing order: each landing forwards its direct dependents once.

## Open Questions

- Should a stack across products (a RESHER change on an unlanded Lagrange change) be allowed? Recommendation: no;
  across a pin the dependency is the pin bump, which already has its own flow.

## Evidence

MEASURED 2026-12-04 by lane lgasyncrev-1204 on 130, window 2026-12-02T14:21Z to 2026-12-04T14:21Z, from
`~dev2/orch/rswave/status.log` (447 lines), `events.log` (3213 lines), `/home/dev1/lanes/rs1202/launches.log`, lane
logs and reports, and `journalctl --user -u rswave.service`. Full tables: `/home/dev1/lanes/rs1202/review-async-1204.md`.

| Fact | Value |
|---|---|
| Slot-minutes idle with work pending (5 slots) | 1237 of 14350; disk guard 562, quota 425, CPU guard 249 |
| `READY` to next `STARTED`, 341 hand-backs | median 0, p75 12, p90 51, max 118 min (2026-12-03T02:25:53Z) |
| Hand-backs with `closed=none` | 291 of 451; 112 name an unlanded dependency, 138 a person or SCR |
| Hand-backs that worked stacked (`stacked-on=`) | 30 |
| Starts from `origin/main` / previous generation / a dependency | 196 / 332 / 0 |
| dev2 sessions started by the oneshot pass that died in seconds | 106 of 122 (two-line logs); journal: 610 `Killing process ... (claude)` |
| Changes at the generation cap with open tasks | 117, 2102 open tasks; their 702 generations: 96 dead at start, 351 closed none |
| Sessions ended on a usage limit without a hand-back | 41 |
