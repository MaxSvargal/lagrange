## Context

The owner wants the platform to do what the orchestrator does by hand, and
then to run the agents at the servers' limits so the metrics show those
limits. The proposal's Why names seven routines and its Non-Goals the
changes that already cover their neighbours. Each group below lands on its
own; none needs another of this change.

## Goals / Non-Goals

Goals: the loop host compiles no routed gate while it is over its floor; a
base conflict, a dependency wait and a queued gate reach no person; disk is
freed before it runs out; a delegated brief comes back by itself; a draft
cannot rewrite approved text; the turn limit follows the measured load and
every step is a metric.

Non-Goals: the proposal's list. No guard is loosened and no approved change
is restated.

## Evidence

MEASURED 2026-11-23 on 130.17.17.61 and 178.172.172.255, read only, by the
platform half of the performance research (`~/orch/perf-platform-1123.md`
on 130.17.17.61). These numbers bear on D1 and D7.

- Route lines in `/home/dev1/loops/_loop/gates/*.log` (2,970 logs,
  2026-11-12 to 11-22; route lines exist since 11-21): 196 runs were routed.
  On 11-22, 72 of 115 runs routed to `check-178` ran there and 43 fell back
  to the loop host. Reasons printed before "refused the run": 26 "idle cores
  below the floor", 11 "all lane-gate seats of lagrange are busy", 9 "the
  bundle failed (fatal: Refusing to create empty bundle.)", 5 `The task
  "gatehouse.remote" could not be found`, 3 "Can't continue due to errors on
  dependencies".
- The missing task is raised on the loop host, not on 178:
  `packages/lagrange_loop/lib/lagrange/loop/gate.ex:216-231` runs `mix
  gatehouse.remote` inside the loop worktree, and that task exists only
  since `e79fbbf40` (2026-11-21). A worktree cut from an older base cannot
  route at all. That supports D1's no-Mix client.
- Routed logs compile on the loop host before the route: for example
  `615a4450-precommit-04a95b6.log` compiled every dependency (ecto, plug,
  ash, open_api_spex) and then printed `route: check-178 refused the run
  (exit 1); running here`. 130 of 2,970 logs (124 precommit, 6 prepush)
  compiled hex dependencies inside the gate. That was 25 on 11-22 and 17 on 11-21,
  against 5 to 16 a day before routing.
- CPU on 130.17.17.61, sampled over 30 s from `/proc/*/stat`, nice 19, at
  load 61 to 68 (16 cores): 11.2 cores busy, 10.75 of them in `beam.smp`.
  By mix task: `mix test` 1.6, `gatehouse.run precommit` 1.4, `compile`
  2.0, `gatehouse.remote precommit` 0.9 (that is the route client of D1
  booting Mix), `format` 0.9, loop daemons (`watch`, `reap`, `steward`,
  `deliver`) 2.0. `vmstat 5`: 52 to 74 runnable, 61 to 65% user, 15 to 18%
  system, 6 to 10% steal, 250,000 context switches a second. CPU pressure
  `some avg60=71.5`.
- 178 at the same time: load 13.2 of 32 vCPU. Over 5 s of `/proc/stat`,
  steal was 4,221 of 17,723 ticks (24%) and idle 49%. That headroom is
  what D1 should reach.
- Per-step cost against load on the loop host
  (`/home/dev1/loops/lagrange/.git/gatehouse/events.jsonl`, `gate_step`
  since 2026-11-15, precommit, passed). Median seconds at load below 16 and
  at 60 or more: `text` 39 and 282, `gettext` 125 and 752,
  `boundary.packages` 61 and 627, `source_rules` 216 and 1,580. D7's limit
  pays back about 4 to 10 times per step.

## Decisions

### D1. The route client sends a bundle and boots no Mix (`coding-loop/FR-764`)

`Gatehouse.GateSlot.Offload` already commits a tree outside every branch,
bundles it over the base the mirror holds, and pipes it to
`ssh HOST lagrange-lane-gate REPO` (`testing/FR-1247`). It lives in
`priv/mix/gate_slot.exs`, which a project loads before it compiles. The
check calls that code from the loop's own VM, which is already compiled,
with `cd:` the worktree and only `git` and `ssh` as children. The seat
runs `mix deps.get` and the gate as it does for every lane-gate bundle.
The floor reads the same one-minute load net of steal that load admission
reads (`coding-loop/FR-523`). Rejected: a shell script beside the
worktree (a second copy of the bundle logic), and running
`mix gatehouse.remote` with `--no-compile` (Mix still loads and checks the
dependencies of a fresh `_build`, which is the cost measured).

### D2. The resolver is FR-470's turn in its own session (`coding-loop/FR-765`)

`coding-loop/FR-470` already specifies the turn, its checks and its one
attempt per base commit. This change turns its gate (`standing:
[base_moved: :merge]`) into a default with an off switch, and starts the
turn as a fresh coder session with the conflicted paths, so the task's own
session context is not spent on a merge. Rejected: a new resolver role
with its own prompt (the coder prompt with the paths already serves), and
retrying a failed session (FR-470 bounds it at one per base commit; a
second attempt on the same inputs is the thrash `coding-loop/FR-363` stops).

### D3. Two named holds, lifted by facts (`coding-loop/FR-766`)

The runner already places holds that `status` lists and that lift when
their cause clears (`coding-loop/FR-445`). `after:TASK` lifts when `git
merge-base --is-ancestor` finds the task's commit in the branch, after the
runner brings in the base or the sibling branch as FR-253 does. `gate:SEAT`
lifts on a seat report with a free seat; the runner keeps the tree, so the
rerun proves the same tree. The dependency match of `coding-loop/FR-528`
decides which coder asks are such waits; this change adds "converged on
another branch" to what it counts as unmet. Rejected: ending the loop with
exit 75 and letting the watch restart it (today's way, which loses the
task's place and reads as a stall).

### D4. The watermark is a share, checked before each start (`coding-loop/FR-767`)

A share works for a 296 GB disk and a small one alike. The check runs in
the watch before a start, not on a timer, so it costs a `statvfs` per start.
It reuses `Lagrange.Loop.Gc`, which already keeps parked and live runs
(`coding-loop/FR-374`), and adds removal of `_build` and `deps` of slots no
run uses; a slot rebuilds from the warm seed when next taken. Rejected:
lowering the daily timer's interval (frees space whether or not it is
short, and still too late on a full day).

### D5. The end is the unit's exit (`coding-loop/FR-768`)

The delegate runs as a `systemd --user` unit in the run slice, so the unit's
exit status is the session's. The watch subscribes to the unit's end (as it
does for run units, `deployment/FR-349`) and writes the inbox item then.
The last message comes from the agent CLI's JSON result. Rejected: polling
the log for a final line (the measured failure), and a wrapper that touches
a done file (a killed wrapper leaves no file).

### D6. The refusal reads the status from the remote's main (`verification/FR-1395`)

The pre-push hook already runs `mix openspec.check` for every branch but
`main`. The new check reads `.openspec.yaml` of each touched change from
the remote's `main` (`git show origin/main:...`), not from the branch, so a
branch that also flips the status to `draft` is still refused
(the same reasoning as `verification/FR-1342`). It applies to every actor
because a person's push is where it was missed. Rejected: extending the
readonly step (it reports a person's edit and passes, by design of
`verification/FR-1003`).

### D7. One step per tick, with hysteresis (`coding-loop/FR-769`)

Five quiet readings to raise and two hot readings to lower make the limit
fall faster than it climbs, so a burst of compiles cannot push the host
far over its floor. Raising only when every slot is taken keeps the limit
from drifting up while the loop is idle. The upper bound is the converge's
limit (`deployment/FR-375`), the accounts' own turn budget. The step is an
event, so `metrics` reads it as it reads every other event. Rejected:
setting the limit from cores over load in one jump (overshoots when load
lags the start of a compile by a minute).

## Risks / Trade-offs

- [The check host becomes the one place gates run] → it refuses at its own
  floor and FR-755 decides whether to wait or fall back; the loop host still
  takes a gate when it is under its floor.
- [An agent resolution merges something wrong] → FR-470's gate on the
  merged tree and its reserved paths stay; the reviewer sees the merge.
- [Removing `_build` of slots costs a rebuild] → only below the watermark,
  and only for slots no run uses.
- [A raised limit overloads memory] → `turn_max` defaults to the converge's
  limit, which already counts memory (`coding-loop/FR-321`).

## Migration Plan

Each setting has an off value (`route_floor: 0`, `resolve_base: false`,
`disk_floor: 0`, `turn_step: false`). Land FR-1395 and FR-767 first: they
need no other group. Then FR-764 on Lagrange's loop, read the load for a
day, then FR-769.
