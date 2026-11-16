## Context

See proposal.md, Why. MEASURED 2026-11-13 on the loop host: 98 host
prepushes, 29 green, 67 red, 25 to 90 minutes of host time per red.
Record: `docs/agents/measurements.md`, "From the host prepush verdicts".
The connection and load incidents of that week are recorded in
`bound-the-loop-database-connections` (lane `loop-db-pool`) and
`take-heavy-run-turns-across-a-hosts-products`.

The host has four resources a gate can run short of, and each consumer
is declared in the inventory already: the accounts' turns, the
repository rows (watch, prepush, serve), the heavy seats
(`GATEHOUSE_HOST_HEAVY_RUNS`, `testing/FR-1231`) and the cluster.

## Decisions

### D1. Four rows, one refusal

`LagrangeHost.LoopBudget.check/1` runs in the inventory's loop rows check,
so `LagrangeHost.load/1` refuses before any play runs, and again in the
loop host play's preflight with the machine's facts.

| Resource | Demand | Supply |
|---|---|---|
| memory | heavy seats x `lagrange_heavy_run_memory` + turns x `lagrange_loop_turn_memory` + serve rows x `lagrange_serve_memory` + the cluster's `shared_buffers` + connections x 10 MB | `ansible_memtotal_mb` less `lagrange_host_memory_reserve` |
| cores | heavy seats x `lagrange_heavy_run_cores` | `ansible_processor_vcpus` |
| connections | `LagrangeHost.LoopConnections.budget/1` (`deployment/FR-376`) | the cluster's `max_connections` less its reserve |
| ports | heavy seats x `lagrange_heavy_run_ports` + serve rows' ports + the tenant allocation (`deployment/FR-228`) + `lagrange_host_reserved_ports` | the heavy-port range, with no overlap (`LagrangeHost.Inventory.port_overlap/2`) |

The refusal names each row that does not fit, each term with its figure
and the variable behind it. Every figure is the inventory's variable,
else the role's default, as `deployment/FR-376` reads its own.

Loop turns do not count against cores: they are mostly waits on the
agent, and `CPUWeight` (`deployment/FR-294`) already orders them behind a
proof. Heavy runs count, because two of them on one core set are what
timed out on 2026-11-13.

### D2. A fixture host

64 GiB, 16 cores, `max_connections` 400. Three heavy seats of 14 GiB and
4 cores, 32 turns of 300 MB, one serve row of 1 GiB, `shared_buffers`
4 GiB, 141 connections, reserve 4 GiB:

- memory: 42 + 9.4 + 1 + 4 + 1.4 = 57.8 GiB, within 60: fits;
- cores: 12 within 16: fits;
- a fourth seat: 71.8 GiB over 60, while 16 cores of 16 still fit;
  refused on memory alone, naming `lagrange_heavy_run_memory`, the 4
  seats and 60 GiB.

The dev host's real figures are read at task 1.1 and recorded there.

### D3. The budget file

A converge that fits writes `~/.config/lagrange/budget.json` for each
loop account: each resource's supply and the per-run need of a heavy run.
`mix gatehouse.heavy` reads it; with no file, admission is by seat only,
as today.

### D4. Admission by need

At admission the queue reads live free amounts: `MemAvailable` less the
reserve, and free connections as `max_connections` less the count of
`pg_stat_activity` less the reserve. The head of the queue starts when a
seat is free and both cover its need (`--need`, else the budget file's
per-run need). Otherwise it stays at the head; nothing behind it jumps
ahead (first come, first served, `testing/FR-1239`), so a large run is
not starved by small ones. `status` names, for the head, the short
resource, its need and the free amount.

### D5. Waiting inside a run

`mix lagrange.db.preflight --need N --deadline MIN` polls the free
connection count every 5 s (a state predicate, not a sleep in a test)
until N are free or the deadline passes. At the deadline it fails
naming the need, the free count and the top holders grouped by
`application_name` (`coding-loop/FR-388`). Without `--need` it keeps its
one-connection check.

## Reuse record

- `LagrangeHost.LoopConnections` (`deployment/FR-376`) for the connection
  row.
- `LagrangeHost.Inventory.port_overlap/2` and `reserved_ports/0` for the
  port row.
- `LagrangeHost.Allocation` (`deployment/FR-228`) for tenant ports.
- `Gatehouse.HeavyRun` (`testing/FR-1239` to `FR-1241`) for the queue.
- `mix lagrange.db.preflight` for the in-run wait.
- The inventory's loop rows check chain for the refusal at load.

Enforcement: `LagrangeHost.load/1` refuses an over-budget inventory; the
queue's admission predicate holds a run that does not fit.

## Risks

- Declared needs drift from real peaks. The role defaults start from the
  slice ceilings of `deployment/FR-294`; `testing/FR-1244` records per-run
  peaks to correct them.
- A head run waiting for memory holds back every run behind it. Its
  deadline (`wait --deadline`, `testing/FR-1240`) bounds the caller's
  wait, and `status` names why.
- `pg_stat_activity` read by the queue needs a connection itself; it uses
  the reserve.

## Open Questions

- Whether a heavy run's need should come from its last measured peak
  instead of a declared figure. Options: (a) declared now, measured once
  `testing/FR-1244` lands; (b) measured now. Recommendation: (a).
- Whether the queue may admit a smaller run past a waiting head. Options:
  (a) never, as D4; (b) when the head has waited less than its deadline
  and the smaller run fits. Recommendation: (a) until starvation is
  measured.
