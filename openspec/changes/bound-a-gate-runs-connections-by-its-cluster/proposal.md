## Why

Two defects on the check host 178.172.172.255 (32 cores, PostgreSQL
`max_connections` 200), both MEASURED 2026-11-24 (design.md, `## Evidence`).

**1. A RESHER gate run opens more database connections than its cluster
holds.** The run `rsdeps-1124.gate2.log` started 30 test lanes and the
storage lane at once, each with `--max-cases 10` and a pool of 10, which is
310 connections against 200. 535 log lines carry Postgres `53300`
(`too_many_connections`), then Oban fails to start, DBConnection checkouts
are dropped after 30 s and three tests time out at 180000 ms. Nothing on the
platform bounds lanes times pool by the cluster's `max_connections`:

- The plan's DB bound exists (`packages/gatehouse/lib/gatehouse/budget.ex:100`,
  `packages/gatehouse/lib/gatehouse/budget.ex:123`) and admission honours it
  (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1651`), but its input is
  only the lane table's optional `db_connections/0` callback
  (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:77`,
  `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1724`). The RESHER table
  does not define it, so `db_cases` is nil and `db_room` is `:infinity`. No
  environment variable and no host setting can supply it.
- A run with a pinned lane count never sees the bound at all
  (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1404`: `[units: plan.units]`
  carries no `db_cases`).
- The host's connection budget (`deployment/FR-376`,
  `packages/lagrange_host/lib/lagrange_host/loop_connections.ex:82`) reserves
  `heavy_runs x gate_need` (16, from
  `packages/lagrange_host/priv/ansible/roles/databases/defaults/main.yml:29`)
  for the gates, but only declares it. Nothing at run time reads it, and it
  counts heavy runs, not lane-gate seats, although a precommit is a light
  gate that runs a whole suite in a seat of its own
  (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:140`).

The second run, `rsdeps-1124.gate3.log`, did not run out of connections
(0 lines of `53300`; 32 lanes of pool 4 is 128). It ran to its seat wall of
3600 s (exit 124) with the plan predicting 1002 s on 32 lanes. It is the same
family only in this: the plan said 5 lanes (`budget: lanes 5`,
line 490 of that log) and 32 ran. That is `testing/FR-1242`'s admission
by idle cores working as written, and no connection figure was in it.

**2. A precommit entry can wait before its unit with no wall time.** A
`lagrange-lane-gate resher precommit` entry waited 4 h with no output and no
child unit (reported by the owner's orchestrator, design.md). The wall time of
`deployment/FR-448` is armed only when the unit starts
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:745`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:748`,
the watchdog at `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:769`),
while the role's own comment says the wall time includes the queue wait
(`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:143`).
Before the unit the entry runs steps with no bound: `cat > "$incoming"`
(`lagrange-lane-gate:512`), a probe fetch (`lagrange-lane-gate:527`), two fetches,
a checkout and a clean in the seat's clone (`lagrange-lane-gate:707`,
`lagrange-lane-gate:708`, `lagrange-lane-gate:722`, `lagrange-lane-gate:723`). A precommit
has no heavy queue (`mix gatehouse.heavy` runs inside the unit); only the claim
lock waits, and it ends itself at 360 s (`lagrange-lane-gate:440`).

Searched first (`db_connections`, `max_connections`, `53300`, `too_many`,
`gate_need`, `before its unit`, `wall time` over `openspec/changes` and
`openspec/specs` on main and every `origin/draft/*` and `origin/land/*`;
the list of changes new on each branch against main):

- `size-the-loop-database-by-its-run-units` (approved, `deployment/FR-376`,
  `deployment/FR-377`, `deployment/FR-379`) counts the loop's own pools and lists "the
  gates' share" and "the cluster's `max_connections`" as non-goals. This
  change is that share. It is not edited.
- `give-each-lane-gate-seat-its-own-test-databases` (on main) names each
  seat's databases; it does not bound connections.
- `admit-whole-suite-runs-one-at-a-time-and-say-the-place` (approved, on
  `origin/land/train8-1124`) runs whole suites one at a time, which would
  hide this defect on one seat; it has no connection figure, and two seats
  or a prepush beside a precommit still meet it. It is not edited.
- `end-a-lane-gate-entry-within-its-wall-and-grace` (approved, on
  `origin/land/train12b-1124`) bounds the end of an entry that ran its unit
  past the wall time. Its D5 writes the deadline at the unit's start, so it
  does not cover an entry that has no unit yet. This change is written to follow it (no `depends_on`: it is not on main yet) and
  does not edit it (item 2 is therefore written here).

## What Changes

- **A run's connection allowance** (`testing/FR-1525`). Gatehouse reads the
  allowance from `GATEHOUSE_DB_CONNECTIONS` when the lane table does not pin
  one, and applies it to both the unpinned and the pinned lane pool. Lanes
  that would take the held cases over the allowance wait, and the run says
  `held there by DB connections`.
- **The host declares and counts the gates' share** (`deployment/FR-581`).
  The `loop_host` play writes `GATEHOUSE_DB_CONNECTIONS` into every lane-gate
  seat's environment: the cluster's `max_connections` less the reserve, the
  loop database and the stagings, over every lane-gate seat of the host.
  `deployment/FR-376`'s refusal also fires when that share is below
  `lagrange_loop_db_gate_need`.
- **An entry's wall time counts from its start** (`deployment/FR-582`). The
  watchdog is armed when the entry starts, the deadline is the start plus the
  wall time, the unit gets the rest, and an entry past its deadline before its
  unit exists ends with the wall time line and exit 124.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1525` (added). It completes `testing/FR-901` and
  `testing/FR-1242` (the budget and live admission).
- `deployment`: `deployment/FR-581` and `deployment/FR-582` (added). They
  complete `deployment/FR-376` and `deployment/FR-448`.

## Non-Goals

- RESHER's own pool rule (`config/test_database.exs`, `tools/gates/test_lanes.ex`
  in resher@0586ceda). Its table pins `RESHER_TEST_POOL_SIZE` to the planned
  cases, so a lane admitted with fewer cases still opens the full pool. RESHER
  follows in its own change; see Consumers.
- Why gate3 ran 3600 s: the RESHER suite's own changes and
  `admit-whole-suite-runs-one-at-a-time-and-say-the-place`.
- The cause of the 4 h wait of item 2: not confirmed (design.md, Evidence).
  The change bounds every unbounded step before the unit, whichever it was.
- Raising `max_connections` on 178.

## Metric

- Gate runs on a check host whose logs hold Postgres `53300`: one of two
  RESHER whole-suite runs on 2026-11-24 (535 lines); target 0. Falsified by
  `grep -c 53300` over a `lane-gate-REPO-N.last.log`.
- Lane-gate entries older than their wall time plus the grace with no unit:
  one for 4 h on 2026-11-24; target 0. Falsified by a `lagrange-lane-gate`
  process older than the wall time plus the grace with no
  `lagrange-lane-gate-REPO-N` unit.

## Impact

- gatehouse: `lib/gatehouse/tests/lanes.ex` (`budget/1`, `pool_opts/2`, the
  hold reason), `lib/gatehouse/budget.ex`; new test
  `packages/gatehouse/test/gatehouse/tests/db_allowance_test.exs`.
- lagrange_host: `lib/lagrange_host/loop_connections.ex`, the `databases` and
  `loop_host` role defaults, `roles/loop_host/templates/lane-gate.env.j2`,
  `roles/loop_host/files/lagrange-lane-gate`; tests in
  `loop_connections_test.exs`, `loop_host_lane_gate_env_test.exs` and a new
  `loop_host_lane_gate_prestart_test.exs`.
- docs: the lane-gate and budget parts of `docs/agents/testing-runs.md`;
  `packages/gatehouse/CHANGELOG.md`, `packages/lagrange_host/CHANGELOG.md`.

## Consumers

- RESHER (`resher@0586ceda:tools/gates/test_lanes.ex`, `lane/4`). Its lane
  table sets `RESHER_TEST_POOL_SIZE` to the planned `--max-cases`. With the
  allowance, admission bounds the cases held at once, so lanes times 2 stay
  within the allowance only when the pool follows the admitted cases: RESHER
  reads `GATEHOUSE_LANE_CASES` (`packages/gatehouse/test/gatehouse/tests/lane_cases_env_test.exs`)
  for its pool. That is a RESHER change, requested by a handoff, not made here.
  Cost until then: a lane admitted with few cases opens its full pool, and
  the worst case is the pool of the planned cases for each admitted lane.
  Escape hatch: `GATEHOUSE_DB_CONNECTIONS` unset keeps today's behavior.
- Every other product's lane table: none define `db_connections/0`; they see
  no change unless the host writes the variable, which it does for every
  lane-gate seat. Their pools are Lagrange's `LAGRANGE_TEST_POOL_SIZE` and
  `--max-cases` (`packages/lagrange_test_kit/lib/lagrange_test_kit/pool_waits.ex:69`),
  already one connection per case, under the budget's two.
