## Why

The owner asked on 2026-11-29 (translated) for research to stabilise every process, because everything is too fragile. Lane lgstable-1129 measured the last 7 days from the loop unit journal, the trainq events, the orchestrator's decisions and holds, the loop databases and 242 lane reports. Its census is the file ~/orch/lgstable-1129.md on the loops host 130; each figure below names that file's row (R1 to R14) and the source lines it cites there.

- At least 1061 agent-hours and CI seat-hours were lost (census section 1b). The two largest causes are stops the platform cannot undo by itself: a hand pause of both loops for host overload (R1, 61.5 h, at least 429 agent-hours) and agent sessions stopped by a usage limit with no automatic resume (R2, at least 212 agent-hours).
- The next three are waits with no bound: 178 idle while work waited (R3, 12.6 h), a run unit that held the RESHER migration lock 9.5 h after its run stopped making progress (R5), and park_ceiling holds that cannot lift themselves (R6: six streams, 196 changes, up to 27.1 h).
- On 2026-11-29 the platform detected 2 of 11 incidents. The owner prompted 3 of the rest. Over the week, no lane stop row names a platform alert that detected a stop and resumed the work (census section 1a).

The state audit (census section 2) finds 22 states where work can wait forever with nothing marking it. Three shapes cover them:

1. **A wait with no deadline.** `Lagrange.Loop.Store.Hold` keeps a `lifts` text whose default is `"resume"`, not a time (`packages/lagrange_loop/lib/lagrange/loop/store/hold.ex:46`). The park_ceiling hold is judged over a stream's last tasks (`packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex:107`), and a held stream starts no task, so its ratio cannot change (default 0.3, `packages/lagrange_loop/lib/lagrange/loop/config.ex:173`).
2. **Liveness measured as "the process exists".** The loop unit restarts on failure every 30 s (`packages/lagrange_loop/lib/lagrange/loop/service_unit.ex:95`), so systemd's start limit never trips. The health collector lists only failed units (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:30`), which the health pass reads (`packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:48`). The RESHER loop failed 49 times in 64 minutes on 2026-11-29 and was never `failed` (census R9). The task run states have no progress bound (`packages/lagrange_loop/lib/lagrange/loop/store/task_run.ex:18`).
3. **An alert that ends at an agent.** Each health finding is one item for the orchestrator, sent through `on_wait` (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:11`). When the orchestrator's and lanes' sessions are stopped (R2), no one reads it. The crash class and its limit (`packages/lagrange_loop/lib/lagrange/loop/crashes.ex:7`) and the idle-red alarm (`packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex:3`) live inside the BEAM they watch, so they cannot fire when that BEAM does not boot.

Open changes read first, so this one sits on them and does not repeat them:

- `prove-the-loop-end-to-end-every-hour` (draft, built): the hourly canary and the host SLOs. This change uses its SLO rows as invariant checks.
- `resume-a-session-the-usage-limit-stopped` and `let-any-account-continue-any-session` (drafts in a train): the resume. This change adds only the invariant that every stopped session is resumed or moved within its bound, and records lane sessions at launch.
- `alert-when-green-stays-behind-main` and `name-a-mirror-green-with-no-owner-or-older-than-its-bound` (drafts): the green-ref lag. This change makes main-green one invariant of the set.
- `deliver-every-landed-fix-to-its-hosts` (draft in a train): the delivery heal for the pin invariant.
- `settle-process-asks-in-the-runner` and `settle-mechanical-stops-before-an-ask` (drafts): the runner's answers. This change adds the ask deadline and the close of asks whose run has ended.
- `land-every-branch-through-a-platform-train-queue` (draft in a train): the queue. This change adds bounds to its waits.
- `fill-the-gate-host-first` and `build-and-test-only-on-the-check-host` (drafts): capacity routing. This change adds the idle-capacity invariant that checks them.

## What Changes

- **`coding-loop/FR-1948`: an invariant checker outside the loop.** A timer runs a set of invariant checks every 2 minutes, from a build that does not share a product checkout's `_build`. It writes a heartbeat. A missed heartbeat, and any alert the orchestrator inbox has not read for 30 minutes, goes to a person channel.
- **`coding-loop/FR-1949`: every active unit makes progress and every resource has a lease.** A loop, run or answer unit whose restart count rises by 3 in 15 minutes, or that has written no progress line for 30 minutes, is an alert. It gets at most two heals: stop, rebuild the app's build when the failure names a missing module, start. Locks, claims and check-host seats carry a lease that progress renews; an expired lease is released and its run parked as `harness`.
- **`coding-loop/FR-1950`: every hold has an owner and a deadline.** Each hold, pause, breaker and train hold records `by`, `until` and a lift check. A machine hold lifts when its check passes. An overdue person hold re-asks its owner. The park_ceiling ratio stops being a hold: it opens a fix item for the stream instead.
- **`coding-loop/FR-1951`: main is green on the full suite within 60 minutes of a landing.** Otherwise landings on that repository stop and a fix item opens for the landing's owner.
- **`coding-loop/FR-1952`: capacity, delivery, disk, asks and sessions have bounds.** These are invariants I5 to I10 of the census:
  - no runnable work waits while 178 seats or loop slots are free for 15 minutes;
  - the agents host runs no build or test;
  - deployed pins equal main within 2 hours;
  - free disk stays above the floor plus a margin;
  - asks are answered or escalated within 4 hours, and closed within 1 hour after their run ends;
  - stopped sessions are resumed or moved within the reset plus 10 minutes.
- **`coding-loop/FR-1953`: fault drills and the weekly vitals.** A drill verb runs the census's fault list against a copy of the loop and records detection and heal times. The weekly vitals report the 178 idle share, the 130 overload share, MTTD, MTTR, the share of incidents healed without a person, tasks closed per day and hand acts. The vitals also report the lane-retirement condition (design D6).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1948` to `coding-loop/FR-1953`.

## Non-Goals

- Building the resume, the queue, the delivery or the capacity routing. The drafts named above do that; this change checks them and holds the bounds.
- New hold kinds. This change folds the existing kinds into one record with a deadline.
- Running a drill against the live loops.

## Metric

Baselines are from the census, section 7:

| metric | baseline | target |
|---|---|---|
| MTTD | 64 minutes (crash loop) to 5 days (178 pin); asks never | at most 15 minutes |
| share of incidents healed without a person | 0 of 11 on 2026-11-29 | at least 90 % |
| 178 idle share with work pending | 10.7 % | under 2 % |
| hand acts (decision rows of kind restart, lift, kill, pin, converge or hotfix) | 1542 rows in 7.7 days | falling to zero |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/invariants.ex` (new): the checks, bounds, heals and their records.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` and `packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex`: read restart counts and progress lines; route unread alerts to the person channel.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units`: write `NRestarts` and the heartbeat beside the failed units.
- `packages/lagrange_loop/lib/lagrange/loop/store/hold.ex`: the `until` attribute and the lift check.
- `packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex`: the ratio opens a fix item instead of a hold.
- `packages/lagrange_loop/lib/lagrange/loop/drill.ex` (new) and the `drill` and `vitals` verbs of `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/invariants_test.exs`, `packages/lagrange_loop/test/lagrange/loop/drill_test.exs` (new).

The apps touched are `lagrange_loop` and `lagrange_host`. The modules are `Invariants`, `Drill`, `HealthPass`, `Hold` and `StreamCost`.

## Consumers

- The person who owns the loops, through the person channel the checker writes (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`).
  Cost: one message per incident, plus one per missed heartbeat.
  Escape hatch: `invariants: :report` records findings and runs no heal.
- The orchestrator and the steward on the loops host, through the findings of `packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex`.
  Cost: a heal can stop and restart a loop unit twice per incident.
  Escape hatch: a per-invariant `heal: false` keeps the alert and drops the heal.
