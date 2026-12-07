## Why

The owner asked on 2026-12-06 whether the loops can run RESHER's 1C stand tasks and whether the loops are ready. They cannot today. The task picker skips every task marked `{person: ...}` or `(attended` as person work (`coding-loop/FR-235`, `packages/lagrange_loop/lib/lagrange/loop/tasks.ex:196`), and RESHER's SCR-003 of change 91 (`openspec/changes/91-build-parity-harness-with-1c/scr/003-live-stand-out-of-loop.md` in the RESHER repository) gave every live-stand task that marker because "the loop host has no stand". Since 2026-12-06 08:02Z the loop host 178 holds the stand key (owner, user gate). The marker now hides machine work behind a person, and the platform has no way to say "this task needs the stand, and only one user of the stand at a time".

MEASURED 2026-12-06 on RESHER `main` at 944979d66 (`git grep` over `openspec/changes/*/tasks.md`): 193 open tasks carry `{person: person/stand-NNN.md}` or `{person: person/NNN-stand-*.md}`, in 33 `*-record-*-parity-goldens` changes and in change 91 (the owner counted 191 in 35 changes on another ref). One of them (109 6.1) also needs a person's answer. Beside the loop, a hand-built stand conveyor (`stand_auto.py` on host 130) drives the stand outside the platform (`agent-sessions-never-stall-the-loops`, design.md, Evidence). There is one stand, and two sessions on it at once break both runs.

## What Changes

- **`coding-loop/FR-2137`: a product declares an exclusive host resource and a task names it.** `.gatehouse.exs` `loop: [resources: [NAME: [...]]]` declares, per resource, the hosts that have it, its capacity, a health probe command, the loop role allowed to use it, and the names (never the values) of the variables its turns get. A task marked `{resource: NAME}` needs that resource. The values live on the host, in the file the host profile names for the resource (`coding-loop/FR-140`), never in the repository.
- **`coding-loop/FR-2138`: one lease per unit of capacity, shared by the loop and outside users.** The lease is a ref `refs/leases/<resource>/<n>` on the resource's lease remote (its `remote:`, else the product's `id_remote:`), taken and replaced under its lease as a change claim is (`coding-loop/FR-344`), renewed while its holder lives and lapsed when it is not. `mix lagrange.loop lease take|renew|drop|status|run` gives the same lease to an outside user, so the stand conveyor and the loop never use the stand together.
- **`coding-loop/FR-2139`: a resource task runs only on a host that has the resource and with a lease.** Elsewhere, or while every lease is held, the task waits with its reason, the change's other tasks run, and the watch starts the change again when a lease frees.
- **`coding-loop/FR-2140`: the resource's variables reach only its role's turn on its task.** No other turn, gate, probe of another resource or child process of the loop sees them.
- **`coding-loop/FR-2141`: resource budgets, recorded artefacts and an offline gate.** The turn's silence bound and wall, and the task gate's wall, come from the resource's settings, not the coder defaults; the task commit carries the files the turn recorded under the resource's `artefacts:` paths; the gate runs without the resource's variables, so it replays the recordings offline; a recorded file that holds a variable's value is never committed.
- **`coding-loop/FR-2142`: a red probe parks the resource's tasks, not the stream.** A red probe parks each waiting task of that resource with the machine kind `resource` and its cause, opens one alert, and counts toward no breaker; tasks without the marker run on, and the watch retries the parked tasks when the probe turns green.

Migration: a product moves its tasks from `{person: ...}` to `{resource: NAME}` by its own SCR; a product that declares no resource sees no change.

## Non-Goals

- Running or changing the stand conveyor. The platform offers it the lease command; adopting it is the conveyor owner's choice (`agent-sessions-never-stall-the-loops`, Non-Goals).
- Moving RESHER's tasks. RESHER writes its own SCR once this change lands.
- Storing a resource's secret values anywhere the platform writes: the repository, the loop database, run events, logs or asks.
- A resource shared across products. A lease lives on one product's claims remote; a second product that needs the same stand declares it and shares the remote, or waits for a later change.
- Choosing which loop host runs a change: the existing placement decides; a host without the resource only waits on those tasks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-2137` to `coding-loop/FR-2142`, and MODIFIED `coding-loop/FR-199`, whose `S4` keeps `lease` out of the orchestrator's tool reference only. They extend `coding-loop/FR-235` (a task with an undeclared or unreachable resource is skipped with its reason), `coding-loop/FR-792` and `coding-loop/FR-795` (the machine kind `resource` and its retry), `coding-loop/FR-344` (the lease uses the claims remote and its replace under lease) and `coding-loop/FR-031` (a resource park is not a coder park).

## Related

- `check-a-task-can-run-before-it-starts` (draft, `coding-loop/FR-567`): its launch report reads `{resource: NAME}` as a declared need once both land; this change does not edit it.
- `agent-sessions-never-stall-the-loops` (draft, `coding-loop/FR-1954`): its agent seat wrapper bounds the conveyor's model usage; the lease here bounds its use of the stand. They compose: `lagrange-agent-seat` around the session, `lease run` around the stand step.
- `route-a-loop-host-to-its-own-seats-first` and `admit-whole-suite-runs-one-at-a-time-and-say-the-place` (approved): seats and suite tickets admit gate runs on one host's cores; neither holds a device across hosts or across a whole turn, so neither is extended.

## Metric

- Open RESHER stand tasks while the stand is idle and 178 holds its key: 193 on 2026-12-06. Target: falling by the loop's throughput once RESHER's SCR lands; 0 tasks skipped as person work only because they need the stand.
- Minutes in which two users held the stand at once: unknown today (nothing records it). Target 0, read from the lease refs' history.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Config` (`resources:`), `Lagrange.Loop.HostProfile` (`resources:` with each resource's `env_file`), `Lagrange.Loop.Tasks` (the `{resource:}` reason), a new `Lagrange.Loop.ResourceLease`, `Lagrange.Loop.Runner` (lease, budgets, artefacts, value guard), `Lagrange.Loop.Agent.Cli` (the turn's variables and silence bound), `Lagrange.Loop.Gate` (variables unset, wall), `Lagrange.Loop.Watch` (probe, restart, alert), `Lagrange.Loop.StreamCost` (no count), `Mix.Tasks.Lagrange.Loop` (`lease`).
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.IdClaims` is reused as it is for the ref replace under lease.
- `packages/lagrange_loop/usage-rules.md`: the marker, the settings and the lease command.
- Products: none until a product declares a resource.

The apps touched are `lagrange_loop` and `gatehouse_openspec`.

## Consumers

- The RESHER loop on 178, whose 193 stand tasks the picker skips today (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex`).
  - Cost: one `resources:` entry naming a lease remote (RESHER sets no `id_remote:` today), one env file on 178, one SCR moving the markers.
  - Escape hatch: keep `{person: ...}` on a task; the loop skips it as today.
- The RESHER stand conveyor on 130 (`mix lagrange.loop lease run stand -- ...`).
  - Cost: one wrapper line around each stand step, from a RESHER checkout that can push to the lease remote.
  - Escape hatch: not calling the command; the loop then cannot see the conveyor, as today.
