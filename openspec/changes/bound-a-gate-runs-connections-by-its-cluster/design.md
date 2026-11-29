## Context

A gate run on a check host splits a suite into lanes. `Gatehouse.Tests.Lanes`
plans the run once (`budget/1`, `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1720`):
`Gatehouse.Budget.plan/2` takes the smallest of a CPU, memory, disk and Docker
bound, which gives `units` and the `cases` of each. It also gives `db_cases`,
the test database's `max_connections` over 2 a case
(`packages/gatehouse/lib/gatehouse/budget.ex:100`), but only when an input
`db_connections` exists. Then `pool_opts/2` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1401`) builds the live
pool: pinned, `units:` alone; unpinned, the machine's slots as the cap, idle
cores as the admission and `db_cases:` as the room that admission keeps
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1651`). A product's table decides what a lane's `--max-cases` and
its database pool are; RESHER's sets both to the planned cases
(`resher@0586ceda:tools/gates/test_lanes.ex`, `lane/4`, which exports
`RESHER_TEST_POOL_SIZE`), and `config/test_database.exs` takes the pool from
it, at most 16.

On 178 the gate runs against one PostgreSQL cluster whose `max_connections`
is 200. The loop host's budget (`deployment/FR-376`) declares a share of it
for the gates, `heavy_runs x gate_need`, and the host's lane-gate seats run
one gate each.

## Evidence

MEASURED 2026-11-24 by this agent (account dev2, 130.17.17.61), reading 178
only through `psql` selects and `/proc/loadavg` as `gate`:

- `show max_connections` on 178 returns `200`. `nproc` returns 32. At the
  reading `pg_stat_activity` held 15 sessions (14 background, 1 active), and
  `/proc/loadavg` read `19.05 37.05 28.53`.
- `~/orch/rsdeps-1124.gate2.log` (seat 1 of `resher`, tree 33677eb3d6e1):
  line 1479 `33 items, 10800 s predicted, about 403 s of wall time on 32
  lanes`; line 1481 `budget: lanes 3 (mem-bound: 14.2 GB free - 6.3 GB
  reserve / 2.0 GB per lane), cases 10 each of 31, pinned`. The log lists 30
  `test-NofN` lanes and the `storage` lane, each `mix test --max-cases 10`,
  started together; `browser-1of2` and `browser-2of2` waited (`machine slots:
  lane browser-1of2 waits, all 32 are held`, lines 1515 and 1516). Each lane's
  pool is its `--max-cases`, 10, so 31 lanes ask for 310 connections of 200.
  Plan `lanes 3` and 31 lanes started: the plan's `units` does not bound the
  unpinned pool, only its `cases`.
- The same log, from 09:39:49 to 09:40:39 (50 s): 535 lines contain `53300`
  (80 `sorry, too many clients already`, 455 `remaining connection slots are
  reserved for roles with the SUPERUSER attribute`), under ten connection
  names `db_conn_1` to `db_conn_10` (the pool of 10). Then 13 `failed to start
  child: Oban` (line 1573 is the first), 20 `connection not available and
  request was dropped from queue after ~30000ms`, and 3 `timed out after
  180000ms` (a test and two properties). The run ended `exit=1` with
  `CPU over wall 7.0 cores, 242 s of idle cores beside waiting lanes`.
- `~/orch/rsdeps-1124.gate3.log` (same tree): line 480 `34 items, 30888 s
  predicted, about 1002 s of wall time on 32 lanes`; line 490 `budget: lanes 5
  (mem-bound: 17.9 GB free - 6.3 GB reserve / 2.0 GB per lane), cases 4 each
  of 24, pinned`. 32 lanes of `--max-cases 4` started (pool 4: 128
  connections), `test-rlast-1of31` waited for a slot (line 525). 0 lines of
  `53300`, 0 dropped checkouts, 0 timeouts of 180000 ms. Its lines say
  `failed under load` and `fails alone on rerun` for RESHER tests, and the last
  two lines are `lane-gate: seat 1 of resher ran over its wall time of 3600 s;
  stopped` and `exit=124` (lines 559 and 560). So gate3 is a wall time
  failure at a lane count of 32 on 32 cores, not a connection failure.
- The gap in the code, read on `origin/main` 526adf831: no lane table of the
  RESHER tree defines `db_connections/0` (`git grep db_connections` over
  resher@0586ceda: no hit); `pinned(table, :db_connections, nil)` has no
  environment fallback (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1724`); `pool_opts/2` pinned branch has no
  `db_cases` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1404`); the only count of the gates' share is
  `heavy * figures.gate_need` (`loop_connections.ex:82`), 2 x 16 = 32 on the
  role's defaults, read by nothing at run time.
- Item 2, reported by the owner's orchestrator (this agent may not log in to
  178, so these are not re-measured): a `lagrange-lane-gate resher precommit`
  entry started 07:02 MSK and was still waiting 4 h later with no output, and
  no `systemd-run` child unit of its own, while other entries ran. What it
  waited on is not known. The code leaves these steps before the unit without
  a bound: `cat > "$incoming"` (`lagrange-lane-gate:512`, a client that holds
  stdin open), the probe fetch (`:527`), the two seat fetches (`:707`, `:708`),
  `checkout` (`:722`) and `clean` (`:723`). The one wait the entry does bound
  is the claim lock, 3600 sleeps of 0.1 s, then exit 75 (`:440`). A precommit
  never enters the heavy queue.

## Decisions

### D1. The allowance is one variable, read in one place

`GATEHOUSE_DB_CONNECTIONS` is a positive integer, the connections the run may
hold at once on the database cluster it shares. `Lanes.budget/1` passes
`pinned(table, :db_connections, "GATEHOUSE_DB_CONNECTIONS")`: a table's own
callback wins, then the variable, then nil (no bound, as today). Everything
else already exists: `Budget.plan/2` turns it into `db_cases` and caps
`total_cases`, and admission keeps the held cases within it.
*Alternative:* have Gatehouse ask the cluster `show max_connections`. Rejected:
the run shares the cluster with the loop and other seats, and only the host
knows the shares; a query would give each of four seats all 180.

### D2. The pinned pool honours it too

`pool_opts/2` adds `db_cases: plan.db_cases` to the pinned branch. A pinned
lane count fixes the ceiling of lanes, not the room of connections.
*Alternative:* a separate check at plan time. Rejected: admission is the one
place that sees the lanes held now.

### D3. A held lane says why

`held_by/1` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1712`) gets `:db`, `held there by DB connections`,
so a run that waits for room says so in its report, as it does for memory and
cores. Without it the 2026-11-24 run would have shown idle cores and waiting
lanes with no reason (`CPU over wall 7.0 cores, 242 s of idle cores beside
waiting lanes`).

### D4. The host divides the cluster over its seats, not its heavy runs

The share one run gets is `(max_connections - reserve - loop database -
stagings) div seats`, `seats` the sum of `LANE_GATE_SEATS` over the host's
lane-gate rows, at least `lagrange_loop_heavy_runs`. A precommit is a light
gate and runs a whole suite in a seat, so heavy runs undercount. On the
role's defaults (200, 20, a loop database of 48, no staging, 2 seats of one
repository) the share is 66. The figure is written to `lane-gate.env` as
`GATEHOUSE_DB_CONNECTIONS` for every row, so it reaches the seat unit's
environment (`lane-gate.env.j2` already writes the row's env; the heavy ticket
records the enqueuer's environment). A host whose share is under
`lagrange_loop_db_gate_need` (16) is refused by the same check as
`deployment/FR-376`, naming the figures and `lagrange_loop_db_max_connections`.
`deployment/FR-376` itself is not changed: its scenarios keep their figures.
*Alternative:* count seats inside `deployment/FR-376`'s budget. Rejected:
its scenarios pin `heavy_runs x 16`; a second figure beside it leaves them
true.

### D5. The wall time counts from the entry's start

`lagrange-lane-gate` takes `entry_start` first, computes `deadline = entry_start
+ wall` before it reads the bundle, and starts the watchdog then, so the
existing `watch_client` ALRM fires whatever step the entry is in. The unit's
`RuntimeMaxSec` is the time left to the deadline plus the grace. An ALRM
before the unit exists writes the wall time line to the run log and the lock,
stops nothing (there is no unit), and exits 124 through the same bounded end
`deployment/FR-575` builds. `$lock/deadline` (`deployment/FR-576`) holds the
entry's deadline, so a claim's staleness counts from it.
*Alternative:* `timeout` around each git step. Rejected: it covers named
steps only, the roles' tests run on macOS where `timeout` is missing, and the
step that hung is unknown.

## Risks

- A run whose allowance is below its lanes' pools waits, so a wall time can
  pass in a run that does not fail. Accepted: a run that waits for connections
  is slower than one that starts and fails; and the line says why.
- The allowance counts 2 a case, one more than RESHER's pool of 1 a case.
  The spare covers Oban and the application's own pools; it is the existing
  `@db_pool` (`packages/gatehouse/lib/gatehouse/budget.ex:13`).
- A pool larger than the admitted cases (RESHER's static
  `RESHER_TEST_POOL_SIZE`) can still pass the allowance. That is a RESHER
  change (proposal, Consumers); until it lands the allowance bounds lanes
  held, not pool.
- D5 starts the clock earlier by the fetch and checkout, a few seconds on a
  warm clone and more on a cold one; a cold clone's first fetch is inside the
  3600 s precommit wall.
