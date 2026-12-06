## Why

The owner asked on 2026-11-23 to automate what the orchestrator still does
by hand, then to load the agents fully so the servers reach their limits and
the metrics show them. Seven routines stand in the way. Each is a decision
the loop or the host can make from facts it already holds.

1. **A routed lane gate compiles on the loop host first.** `on_seat/5`
   starts `mix gatehouse.remote` inside the run's worktree
   (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:257`) with
   `MIX_ENV=test` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:107`),
   so Mix compiles the dependencies and the project on the loop host before
   the task reaches the check host. A compile failure there prints no seat
   line and is reported as `refused the run`
   (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:264`), and the gate
   then runs locally, compiling again.
2. **A base-moved conflict is an orchestrator ask by default.** The runner
   resets the branch and asks a person to "merge the base into the branch
   resolving these paths, then answer"
   (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1154`,
   `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1166`).
3. **Waits become asks.** A gate that waited out its heavy seat ends the
   loop with exit 75 (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1562`),
   and a task whose earlier task has converged in another run but is not on
   this run's branch parks with a coder's ask.
4. **Disk is freed by a daily timer or by hand.** `mix lagrange.loop gc`
   (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:2`) runs once a day per
   account, and `mix gatehouse.disk` only refuses a run that would not fit.
5. **Delegated briefs are run and watched by hand.** The orchestrator starts
   an agent on a second account, polls its log, and pastes the result back.
6. **A draft branch can edit an approved change.** The readonly step blocks
   only an agent's edit; anyone else's is reported and passes
   (`packages/gatehouse/lib/gatehouse/readonly.ex:7`). On 2026-11-23 a draft
   branch edited two approved changes and only review caught it.
7. **The turn limit only ever goes down by hand.** The limit is the smaller
   of the cores and the memory over `run_memory`
   (`packages/lagrange_loop/lib/lagrange/loop/limits.ex:57`), or what a
   steer set; load admission makes a new turn wait
   (`packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:4`), but
   nothing raises the limit while every seat is idle.

## Evidence

MEASURED 2026-11-23 20:36 MSK (owner's brief): loop host `dev1` (16 cores)
at load 88, 5.5 per core; check host 178 (`gate@178.172.172.255`, 32 vCPU)
at load 6.6, 0.2 per core. Most of `dev1`'s CPU was `beam.smp -S 2:2`
compiles of loop worktrees started by routed gates (item 1).

MEASURED 2026-11-22 16:00 MSK on `dev1`, as recorded by the draft
`cut-the-orchestrators-load-found-on-1122` (branch `draft/lessons-1122`):
146 open orchestrator asks; 20 of them "the base main moved ... and
conflicts with branch loop/X"; 29 naming a dependency that has not landed;
769 orchestrator decisions in 3 days, 119 of them about host load.

MEASURED 2026-11-23, while this draft was written, on 130.17.17.61 (the host of `dev1`
and `dev2`): `/` at 96% used, 13 GB free of 296 GB. Each loop worktree's
`deps` and `_build` take about 420 MB.

MEASURED by the orchestrator on 2026-11-22: a delegated agent printed a
final "still waiting" line, and its log was written only when its process
exited, so a log poll could not tell a finished agent from a running one.

MEASURED by the orchestrator on 2026-12-06: it answered about 25 asks by
hand, most addressed to the person with a machine cause: "missing_machine:
slot's deps/lagrange is behind mix.lock", "needs_person: deps/ and _build/
belong to dev1, not claude3; a person has to chown", "disk 458 MiB free",
"gate stopped at its wall time of 3600 s" on a host at load 35 to 54. Each
time the cause was gone (host moved, deps refreshed) and the answer was to
merge main and retry. `coding-loop/FR-766` keeps a self-clearing wait out of
the inbox; a machine cause a check can read is the draft
`address-machine-causes-to-the-steward`.

## What Changes

- **`coding-loop/FR-764`: a routed gate's compile runs on the check host.**
  While the loop host's one-minute load per core is above the route floor
  (host profile `route_floor`, default its `load_per_core`), a routed
  `precommit` or `prepush` sends the tree's bundle to the seat without
  booting Mix in the worktree; the whole gate, compile included, runs there.
  The loop host runs agent turns only.
- **`coding-loop/FR-765`: a base conflict starts a resolver session by
  default.** The runner runs the agent resolution of `coding-loop/FR-470`
  with no standing setting, in a coder session of its own, and opens the ask
  only when that session fails.
- **`coding-loop/FR-766`: a wait the loop can clear itself is never an ask.**
  A task blocked only by an earlier task of its change that is not on its
  branch, or by its gate queued behind another run, waits under a hold
  that names what it waits on and resumes when that clears.
- **`coding-loop/FR-767`: a disk watermark.** When free space on the loop
  host falls below `disk_floor` (a share, default 10%), the watch runs `gc`
  of finished worktrees and their `_build` before it starts a run, and
  reports what it freed.
- **`coding-loop/FR-768`: delegation.** `mix lagrange.loop delegate BRIEF
  --account NAME` runs a brief as an agent on a named account of the loop,
  knows the end by the process exit, and puts the result in the
  orchestrator's inbox.
- **`verification/FR-1429`: a draft branch may not edit an approved change.**
  Pre-push of a `draft/*` branch refuses a diff to an approved change's
  proposal, specs or design and names the change.
- **`coding-loop/FR-769`: load-driven concurrency.** The watch raises its
  turn limit by one while every seat's load per core stays under the floor,
  lowers it by one above it, within bounds, and records each step.

## Non-Goals

Each item below is already specified elsewhere; this change adds nothing to
it and builds on it.

- Waiting for a lighter check host after a refusal, and the refusal's exit
  status: draft `compare-both-seats-load-per-core-before-a-refused-gate-falls-back`
  (`coding-loop/FR-1503`, branch `draft/route-178-1122`). FR-764 changes
  where the compile runs, not what happens after a refusal.
- One seat count for every ticket of a heavy queue: draft
  `admit-every-heavy-ticket-on-the-recorded-seat-count` (`testing/FR-1526`,
  being written in the `draft/route-178-1122` rework, not yet on origin).
- The check host's effective cores: draft
  `count-a-hosts-effective-cores-in-its-load-rules` (branch
  `draft/effective-cores-1122`).
- The agent's resolution turn itself, its checks and its one attempt per
  base commit: approved `decide-overflows-and-base-moves-by-a-standing-setting`
  (`coding-loop/FR-470`, `coding-loop/FR-253`). FR-765 only makes it the
  default and gives it its own session.
- A dependency wait read from task numbers in an ask, and its queueing after
  the predecessor: approved `keep-a-product-loop-moving-in-task-order`
  (`coding-loop/FR-528`, `coding-loop/FR-531`). An answer to a blocked run:
  approved `close-every-ask-its-run-can-no-longer-take`
  (`coding-loop/FR-740`). The inbox holds decisions, `status` holds waits:
  approved `keep-the-inbox-to-decisions` (`coding-loop/FR-421`).
- The daily gc, the scratch ceiling and the up-front disk refusal: approved
  `keep-a-hosts-workspace-under-a-ceiling` (`coding-loop/FR-352`,
  `deployment/FR-357`) and approved `keep-lanes-from-filling-the-disk`
  (`testing/FR-1057`, `testing/FR-1061`).
- A delegate account's right to run loop commands without the loop's
  secrets, served commands and the remote client, a red that only load made,
  heavy test commands through the queue, batched landings and push
  read-back: draft `cut-the-orchestrators-load-found-on-1122`
  (`deployment/FR-547`, `coding-loop/FR-756` to `FR-761`,
  `testing/FR-1488`). FR-768 runs a brief through the delegate row of
  `deployment/FR-547`; it does not grant the row.
- Orchestrator drafts never edit approved text: approved
  `ship-the-orchestrator-skill` (`coding-loop/FR-125`), a rule for the
  orchestrator. FR-1429 makes the push itself refuse.
- Waiting while the load is high: approved
  `admit-coders-and-agents-by-measured-load` (`coding-loop/FR-618`) and
  `coding-loop/FR-412`. Counting every unit against the limit: approved
  `count-every-run-unit-against-the-turns-limit` (`coding-loop/FR-552`).
  The converge's turn limit: `deployment/FR-375`, which FR-769 takes as its
  upper bound.
- Lowering a compile VM's schedulers: `GATEHOUSE_VM_SCHEDULERS` already
  takes a positive integer (`coding-loop/FR-419`, `testing/FR-1284`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-764` to `coding-loop/FR-769` (added).
- `verification`: `verification/FR-1429` (added).

## Assumptions

- The check host's mirror holds the run's base, as it does for the lane
  gate's bundles today (`deployment/FR-370`).
- A coder session can be started for the resolution with the run's account
  pool; it counts against the turn limit like any turn.
- `dev2` and `dev1` share one host; free disk is read for the file system
  that holds the loop's worktrees.

## Consumers

- Lagrange: its loop on `dev1` (`/home/dev1/loops/lagrange`) routes to
  `check-178` and is the measured case.
  Cost: one no-compile route client, one watch tick step for disk and one
  for the limit, a delegate command, one openspec check.
  Escape hatch: `route_floor: 0` keeps today's route,
  `loop: [resolve_base: false]`, `disk_floor: 0`, `turn_step: false`.
- RESHER: `mix.exs` depends on `lagrange_loop` and its loop on `dev1`
  (`/home/dev1/loops/resher`) routes to the same lane gate on 178.
  Cost: none until it moves its pin; then the same settings.
  Escape hatch: the same settings, each with its off value.

## Metric

| Item | Baseline | Target |
|---|---|---|
| 1 Compiles on the loop host per routed gate | 1 or 2 (MEASURED 2026-11-23) | 0 while over the floor |
| 1 Loop host load per core during routed gates | 5.5 (MEASURED 2026-11-23) | under `load_per_core` |
| 2 Base-moved asks | 20 open (MEASURED 2026-11-22) | only failed resolutions |
| 3 Asks that are waits | 29 open (MEASURED 2026-11-22) | 0 |
| 4 Hand disk clean-ups | each time free space ran short | 0, each gc reported |
| 5 Orchestrator polls per delegated brief | many | 0 |
| 6 Approved changes edited by a pushed draft | 2 (2026-11-23) | 0 |
| 7 Turn limit steps recorded | 0 | one row per step, read by `metrics` |
