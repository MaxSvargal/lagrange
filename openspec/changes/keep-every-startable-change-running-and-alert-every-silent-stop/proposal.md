## Why

The owner's rule (2026-11-29, translated): the servers must never idle while work exists, and the loop must take tasks by itself. On 130 between 12:00Z and 12:40Z the loops stopped five ways and nothing said so:

- The RESHER watch unit crash-looped 46 times from 11:19Z to 12:22Z: its product's `_build/dev/lib/resher/ebin` was gone after a deps change, and `mix lagrange.loop watch` died on `Resher.Extensions.Expr.CustomEq.name/0 is undefined`. The watch configures its apps without compiling the product (`lagrange@2dc4f0ba6:packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:316`, `coding-loop/FR-509`), and the health pass reads only failed units (`lagrange@2dc4f0ba6:packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:48`, `lagrange@2dc4f0ba6:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:30`); a restarting unit never fails.
- Run unit `lagrange-loop-44e51be2` stayed active after its loop ended failed in the database. The watch reaps only live loops (`lagrange@2dc4f0ba6:packages/lagrange_loop/lib/lagrange/loop/watch.ex:1822`), so nothing stopped it, and the run units the user manager lists count as loops in flight.
- Seven Lagrange and RESHER streams were held by `park_ceiling`, which counts every park and harness fault (`lagrange@2dc4f0ba6:packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex:98`), while most parks were the machine's: a missing build link, load, a missing host, a hook timeout.
- RESHER `08-add-notifications-and-integration-framework` and `15-build-print-forms-engine` have open tasks, but the watch printed no line for them and started nothing: their newest loop ended `converged`, so the watch counts them as run (`ran`), and only a failed or stalled loop gets a line (`lagrange@2dc4f0ba6:packages/lagrange_loop/lib/lagrange/loop/watch.ex:1356`, `lagrange@2dc4f0ba6:packages/lagrange_loop/lib/lagrange/loop/watch.ex:777`). Forty-eight tasks of `13` and every change behind it wait on them.
- 266 runs wait on an ask; 66 of them belong to a loop a newer loop of their change superseded, and no answer can reach them (`lagrange@2dc4f0ba6:packages/lagrange_loop/lib/lagrange/loop/inbox.ex:344` withdraws only tasks the picker skips). A harness park waits for the base to move even once the load and disk are fine again (`lagrange@2dc4f0ba6:packages/lagrange_loop/lib/lagrange/loop/machine_parks.ex:110`).
- 178 sat idle while 130's turns waited on 130's load and asks; the orchestrator watches that by hand with a bridge script.

## What Changes

- **A crash-looping loop unit is an alert, and the watch builds before it reads (`coding-loop/FR-1942`).** The health pass raises `restarts:ACCOUNT:UNIT` for a loop unit that restarted more than 3 times in 15 min, naming its last error line. The watch runs `mix compile` in its checkout once per tree of `HEAD` before each tick; a red build keeps one `build` alert and the watch holds its ticks until the tree moves, instead of crashing.
- **The watch stops a unit its loop no longer needs (`coding-loop/FR-1943`).** An active `lagrange-loop-<id>` unit whose loop ended in the database is stopped once `stale_after` passed; a live loop with no record for `limit_wait` seconds, no process in its unit but the VM's and no turn wait (load hold, usage limit) has its unit stopped and ends failed as an orphan.
- **Only a coder's park holds a stream (`coding-loop/FR-1944`).** The breaker's window leaves out harness faults and every park the machine or a wait caused: a run kind other than `agent`, an `environment`, `blocked_kind` or `hold` in the verdict.
- **A change whose newest loop ended with open tasks starts again (`coding-loop/FR-1945`).** A converged or waiting newest loop no other rule names waits on its run's ask with a line, or on the next base commit when a loop of it already started at this one, or starts again from its branch.
- **Asks that need no answer leave the inbox (`coding-loop/FR-1946`).** A waiting run whose change has a newer code loop is withdrawn naming that loop; a harness park is retried once the host's load is under its cores and its disk over the floor, without waiting for the base to move.
- **An idle check host is an alert (`coding-loop/FR-1947`).** While work waits (live loops on a turn hold, a change a watch may start, open asks, queued lanes), every check host's load is under a quarter of its CPUs and the loops run fewer than 3 agent sessions, with no usage refusal for 15 min, the health pass raises `idle:HOST` naming the top cause. It replaces the orchestrator's bridge `~/orch/watch-health-bridge.sh`.
- **The collector reads restarts, agents and the check hosts' load (`deployment/FR-1686`).** `lagrange-health-units` writes `restarts-ACCOUNT.txt`, `agents-host.txt` and `checkload-HOST.txt`; `lagrange-lane-gate REPO load` prints a check host's load and CPUs and takes no seat.

## Related approved changes

- `hold-a-stream-only-for-the-parks-its-agents-caused` (`coding-loop/FR-715`, `FR-716`, approved, no task ticked): its own-park window. `coding-loop/FR-1944` is the smaller rule built now; `park_min` and the host item stay with it.
- `collect-ended-loop-units-and-count-only-real-failures` (`coding-loop/FR-662`) collects failed units; `coding-loop/FR-1943` stops active ones.
- `close-every-ask-its-run-can-no-longer-take` (`coding-loop/FR-736` to `FR-740`): ended runs' asks. `coding-loop/FR-1946` adds the superseded run, which it does not name.
- `coding-loop/FR-431` (`host_idle`) reads only this host; `coding-loop/FR-1947` reads the check hosts.

## Non-Goals

- Moving the turn admission off 130's load: `start-work-by-server-load-only` (draft).
- RESHER task text: `15` tasks 2.4 and 8.3 ask for measurements on 130; under the owner's rule they run on 178 like every check, which is the product's own task edit.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1942` to `coding-loop/FR-1947` added.
- `deployment`: `deployment/FR-1686` added.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch`, `Lagrange.Loop.ProductBuild` (new), `Lagrange.Loop.StreamCost`, `Lagrange.Loop.Inbox`, `Lagrange.Loop.MachineParks`, `Lagrange.Loop.HealthPass`, `Lagrange.Loop.HealthPass.Units`, `Lagrange.Loop.HealthPass.Idle` (new), `Lagrange.Loop.HealthPass.Trainq`, `mix lagrange.loop watch`.
- `lagrange_host`: role `loop_host` files `lagrange-health-units` and `lagrange-lane-gate`, template `lagrange-health.service.j2`.
- Hosts: a converge of 130 (collector, health service) and of 178 (the lane gate's `load`), then a restart of the watch units.
