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

### D5. The last task's commit is the hand-back

`finish/3` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:889`) runs the finish gate in the slot, then
`archive/3` and `land/3` call `Land.queued/5` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1172`), which polls
the lander every second from the slot (`packages/lagrange_loop/lib/lagrange/loop/land.ex:150`). The loop instead
pushes, enqueues and ends at the last task; the lander runs the finish gate and the rehearsal of `coding-loop/FR-252`
on its seat and turns a red into a fix task by `coding-loop/FR-2024`. The enqueue of `coding-loop/FR-556` becomes the
default; no setting keeps the in-slot finish.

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

MEASURED 2026-12-04 on the Lagrange loop host 217 (`/home/loop/loops/_loop`, events of the 24 h before 14:40, the
roadmap on `03d420fc37`; tables in `docs/harvest/async-checks-review-2026-12-04.md`, W7, W11 and W12). The same
couplings hold for the Lagrange loop:

| Fact | Value |
|---|---|
| Approved changes waiting on an unmet dependency (`verification/FR-1293`, read at the base commit, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1243`) | 218 of 728; top blockers `drive-a-loop-from-a-chat-within-limits` 12, `land-every-lane-through-one-queue` 10 |
| `green` behind main; changes landed in 24 h | 1,607 commits; 0 |
| Base red (`red_base` item at `104cd987`) | since 2026-11-29, no expiry |
| Finish prepushes run in a slot (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:889`) | 11, 42,049 s; red ones median 5,086 s, p90 11,107 s |
| Heavy seat waits in the gate logs | "waiting for mix prepush" 1,573; for a hand-back 432; for an Axonn lane 360 |
| Tasks of one loop held behind an earlier task's wait (`packages/lagrange_loop/lib/lagrange/loop/settle.ex:260`) | 55 events in 7 days; loop `dc460ede` lost 2.2, 3.1, 4.1 and 4.2 at 09:07:49 |
| Loops ended by the watch's reaper during a gate (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:2391`, 1,800 s of silence) | `a0248ef1`: precommit 12:41:30 to 13:12:18 killed by SIGTERM, then 17 answer-delivery failures to 14:17:54 |

A Lagrange start on a handed-back branch reads `refs/heads/loop/<change>/*` on the mirror; where a change has several
loop branches, the one with the most ticked tasks, then the newest commit, is the one to stack on. The runner already
cuts a branch from a dependency's branch (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2303`).
