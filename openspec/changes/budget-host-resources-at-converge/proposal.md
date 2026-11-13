## Why

The loop host runs out of something every few days, and the gate that
meets the shortage fails instead of waiting. MEASURED 2026-11-13 on the
loop host (`~/loops/logs/prepush-*.exit` and `.log`): of 98 host
prepushes, 29 were green and 67 red, and each red cost 25 to 90 minutes of
host time. Among the reds of that week:

- connections: 340 idle sessions of the loop owner on a cluster of 400,
  and a product's prepush refused with "not enough PostgreSQL
  connections: 6 of 400 free, need 16" (MEASURED 2026-11-13,
  `bound-the-loop-database-connections` on lane `loop-db-pool`);
- memory and cores: two products' prepushes ran at once and slowed each
  other into test timeouts (MEASURED 2026-11-13,
  `take-heavy-run-turns-across-a-hosts-products`).

Each resource has a partial guard in its own change, and none of them
sees the others:

- `bound-the-loop-database-connections` (in flight on lane
  `loop-db-pool`) sizes each loop process's pool, names it with an
  `application_name`, gives the loop database a `CONNECTION LIMIT`, and
  refuses at load an inventory whose connections do not fit
  (`deployment/FR-376`, `deployment/FR-377`). Its Non-Goals leave "a gate
  that waits for free connections with a deadline instead of failing".
- `give-the-main-proof-priority-on-a-loop-host` puts ceilings on
  `prepush.slice` and `app.slice` (`deployment/FR-294`), and
  `budget-each-loops-machine-share` refuses tenant loop slices that do
  not fit with the release floors (`deployment/FR-241`), but nothing adds
  the heavy seats, the loop turns, the cluster and the serve releases of
  one loop host into one figure.
- The heavy-run queue (`testing/FR-1239`) admits a run to a free seat
  whatever memory or connections are free, and the run then fails in its
  first minutes.

## What Changes

- **One budget at converge** (`deployment/FR-378`). The loop host's
  converge counts memory, cores, PostgreSQL connections and ports from
  the inventory: the loop turns of each account, each process's pool,
  the heavy seats, the serve rows and the cluster. It refuses, before any
  change, an inventory over any of the four, naming every figure and the
  variable that changes it. The connection figure is the one
  `deployment/FR-376` counts; this change adds the other three and one
  refusal. A converge that fits writes the budget to the host, where the
  queue reads it.
- **The queue admits by need** (`testing/FR-1252`). A queued heavy run
  carries its declared need of memory and connections. The queue admits
  it to a free seat only when the live free amount covers that need, and
  otherwise keeps it queued, with `status` naming the short resource. A
  run never starts into a shortage it can see.
- **A gate short of a resource waits with a deadline** (`testing/FR-1253`).
  A preflight inside a run that finds too few free connections or too
  little memory waits on the state until a deadline, then fails naming
  the resource, the need, the free amount and the holders by
  `application_name`. It does not fail at once.

## Non-Goals

- Pool sizes, `application_name`, the loop database's limit and the
  connection budget's formula: `bound-the-loop-database-connections`
  owns them; this change reads its figure.
- Slices, weights and ceilings of `deployment/FR-294` and
  `deployment/FR-241`: this change reads them as declared.
- Sizing a production host. `harden-the-shared-host`
  (`deployment/FR-205`) budgets products' floors and connections on a
  serving host.
- Admitting test lanes inside one run. `spend-a-gates-wall-time-on-its-idle-cores`
  (`testing/FR-1242`) admits lanes as cores free within a step.
- Converging any host. The landing and the host steps are the
  orchestrator's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-378`.
- `testing`: adds `testing/FR-1252` and `testing/FR-1253`.

## Impact

- `lagrange_host`: a new `LagrangeHost.LoopBudget` called from the
  inventory's loop rows check beside `LagrangeHost.LoopConnections`; the
  `loop_host` role writes `~/.config/lagrange/budget.json`; role defaults
  for each need.
- `gatehouse`: `Gatehouse.HeavyRun` (admission by need, `status` lines,
  `enqueue --need`); `mix lagrange.db.preflight` in `lagrange_kernel`
  (`--need N --deadline MIN`).
- Inventory: new optional variables `lagrange_host_memory_reserve`,
  `lagrange_heavy_run_memory`, `lagrange_heavy_run_cores`,
  `lagrange_heavy_run_ports`, `lagrange_loop_turn_memory` and
  `lagrange_serve_memory`, each with a role default.
- A host whose inventory does not fit is refused at converge; design D2
  works a fixture host's figures, and task 1.1 records the dev host's.

## Metric

- Host prepush reds whose cause is a short resource (a connection
  refusal, an out-of-memory kill, a port in use, a test timeout under
  load): counted from `~/loops/logs/prepush-*.log` in the week before and
  the week after landing; target 0 after.
- Runs that wait for a resource and then pass: counted from the queue's
  status log; reported, no target.

## Assumptions

- `bound-the-loop-database-connections` lands first or with this change;
  `LagrangeHost.LoopConnections.budget/1` gives the connection figure.
  Until it lands, the connection row of the budget is skipped and named
  as skipped.
- The converge can read the machine's memory and cores from Ansible facts
  (`ansible_memtotal_mb`, `ansible_processor_vcpus`).
- A heavy run's need is declared, not measured live: the role default
  until `testing/FR-1244` records per-run peaks to set it from.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`
  and every `mix gatehouse.heavy enqueue`: a run may wait in the queue
  longer, and starts only when it fits.
  Cost: queue time instead of a red run.
  Escape hatch: `--need 0` enqueues with no need.
- `packages/lagrange_host/lib/lagrange_host/inventory.ex`, for the dev
  loop host's inventory with its Lagrange and RESHER rows: refused at
  converge if over budget.
  Cost: a person sets the figure the refusal names.
  Escape hatch: each need is an inventory variable.
- RESHER's test database preflight (`mix resher.test.db --preflight`),
  which refuses at once today: it can call `mix lagrange.db.preflight
  --need 16 --deadline 20` and wait.
  Cost: one line in the product.
