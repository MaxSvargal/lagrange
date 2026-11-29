## Context

Motivation: proposal.md, Why. State on origin/main a3afd98a1 and dev-server-host 31847f7:

- `Lagrange.Config` gates `lookup/2` on `Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config)`, both evaluated when `lagrange_resource` compiles. The umbrella builds every app in its own env, so Axonn and the packages' suites see the overlay. A product that depends on `lagrange_resource` by path or git builds it in `:prod`. `lagrange_test_kit` is `only: :test, optional: true` in `lagrange_resource`'s deps, so in a `:prod`-built dependency it is not even ordered before it.
- `LagrangeApp.Config`, `Clock`, `Env` and `Port` use `Application.compile_env(:lagrange_app, :test_kit, false)`, and `LagrangeTestKit.Switch.check!/0` refuses a kit case in a `lagrange_app` product with the switch off. This is the `testing/FR-056` pattern; `Lagrange.Config` predates it.
- Row env: `loop_host/tasks/repo_env.yml` writes `~/.config/lagrange/<row>.env` and a drop-in for the loop unit only (`deployment/FR-301`). `lagrange-prepush` reads `prepush.env` or `prepush-<repo>.env` (`deployment/FR-256`, `FR-360`) and starts the unit with fixed `--setenv` values (`DOCKER_HOST`, `GATEHOUSE_*`, `LAGRANGE_CANARY_MIRRORS`, `PREPUSH_DERIVE`).
- RESHER selects its test database in `config/test_pg_container.exs` from `RESHER_TEST_PG=container`: the container `resher-pg-test`, `postgres:17.11-alpine`, tmpfs, `fsync=off`, `synchronous_commit=off`, `full_page_writes=off`, `max_connections=200`. The kit's `lagrange-test-pg` has the same durability settings and `max_connections=1000`.
- `budget-each-loops-machine-share` (approved, 0/10) plans `deployment/FR-243`: a separate host cluster with durability off, `CREATEDB` roles, and no Docker for loop accounts. Converge SCR-001 (accepted) runs the kit's containers under rootless Docker per account. These two disagree on Docker. A measurement is the input both lack.

## Goals / Non-Goals

**Goals:**

- A product's per-test configuration works through `Lagrange.Config` when the product depends on the framework as a package.
- What a loop row declares for its tests holds in that repository's prepush runs.
- The test database on dev1 is chosen by a recorded measurement.

**Non-Goals:**

- A third database arm built for this change. The `FR-243` cluster joins the measurement only if task 1.4 of the budget change has landed by then.
- A per-repository prepush setting other than the row's env.

## Decisions

### D1. The overlay switch: the package's own `:test` build, or the product's switch

```elixir
@overlay Mix.env() == :test or Application.compile_env(:lagrange_resource, :test_kit, false)

if @overlay do
  defp lookup(app, key) do
    case apply(LagrangeTestKit.Config, :override, [app, key]) do ...
```

- The kit is called through `apply/3` at run time. Build order and `Code.ensure_loaded?/1` at compile time no longer decide it, and a `:prod` build without the switch holds no reference to the kit (`testing/FR-056/S4`).
- `Lagrange.Config.overlay?/0` returns `@overlay`.
- `LagrangeTestKit.Switch.check!/0` gets a second clause: under `:test`, when `Lagrange.Config` is loaded and `overlay?/0` is false, it raises and names `config :lagrange_resource, test_kit: true`.
- The `Mix.env() == :test` arm keeps the umbrella and the packages' own suites as they are, so they need no config line.

Rejected:

- `env: :test` on the product's `lagrange_*` entries. Every product would have to know this, and every other `Mix.env()` branch in those packages would flip with it.
- A run-time check on every read. It costs every production read, and `FR-056` says a `:prod` build carries none of it.
- Moving `Lagrange.Config` readers onto `LagrangeApp.Config`. A product on `lagrange_resource` alone has no `lagrange_app`.

### D2. Row env into the prepush unit

`prepush.env.j2` gets `PREPUSH_ROW_ENV=<home>/.config/lagrange/<row>.env` for each repository (empty when the row has no `env`). `lagrange-prepush` reads that file line by line, the format `repo_env.yml` writes, and adds one `--setenv=NAME=VALUE` for each line. It adds them before its own `--setenv` values, so its own win when a name repeats. Before the unit starts, the run's log gets one line naming each row variable dropped for a clash.

Rejected:

- `EnvironmentFile=` through `systemd-run --property`. It would pass the values, but a clash would then be resolved silently.
- Copying the row's env into `prepush.env`. Two writers would hold one value.

### D3. The A/B run and its decision rule

The run uses one RESHER tree (the `main` head at the time), the same seat, and alternates A (no `RESHER_TEST_PG`), B (`container`), A, B. It runs only when no other heavy run holds the host slot. For each run it records:

- the test lane's wall time, its sync and async blocks, and the browser and storage lanes;
- CPU over wall;
- the `budget:` line;
- load average at start and end;
- `SHOW fsync` from the database the run used.

Rule:

- B wins when the median test-lane wall time of B is at most 0.85 of A's and B adds no failure.
- Then the `resher` row keeps `RESHER_TEST_PG: container`. Otherwise the line is removed.
- Either way, the row in `docs/agents/measurements.md` names the figures, and the budget change's design D3 gets them as input for `FR-243`.

The rule is checked by the person task's record, not by a gate: one run on one host is evidence, not a ratchet.

## Alternatives rejected

- Measuring on the MacBook. The fault being measured is dev1's disk and load.
- Switching dev1 to the container without a measurement. The `FR-243` cluster may beat both arms, and a figure is what the budget change needs.

## Enforcement

- D1: `testing/FR-056/S6` (a fixture product built as a dependency sees `with_config/2` through `Lagrange.Config` in an async test) and `S4` (unchanged: no kit reference in `:prod`), plus `Switch.check!` at `use` time.
- D2: `deployment/FR-512/S1` and `S2`, over a stubbed `systemd-run` in the way `systemd_run_no_expand_test.exs` stubs it.
- D3: the person task's `MEASURED` row and the decisions log entry for the row edit.

## Reuse record (Principle XI)

| Need | Candidates | Choice and reason |
|---|---|---|
| Compile switch | `Application.compile_env/3` (`LagrangeApp.Config` pattern); `Mix.env/0`; a dependency `env:` | `compile_env` plus the package's own `:test`: the `FR-056` pattern already in the tree |
| Switch refusal | `LagrangeTestKit.Switch.check!/0`; a new check module | extend `Switch`: one place for the reader switches |
| Row env into a unit | `systemd-run --setenv`; `--property=EnvironmentFile=`; `env -S`; copy into `prepush.env` | `--setenv` per line: clashes resolved and logged in one place |
| Fixture product built as a dependency | `testing/FR-1088/S1` fixture shape (`make-the-test-kits-catch-a-products-faults`); a new Mix project under `tmp_dir` | the `FR-1088` shape under `tmp_dir`; that change's fixture is not landed, so S6 builds its own small one |
| Measurement record | `docs/agents/measurements.md`; `Gatehouse.Tests.Speed` timings | measurements row, with `_build/test/timing` files attached when RESHER 207 has Watchdog on |

## Risks / Trade-offs

- [A row variable changes a gate's behaviour in prepush that it did not change in the loop] -> The row's env already runs every loop task. Prepush now matches the loop, and gate variables still win.
- [Load on dev1 swamps the A/B difference] -> ABAB order, recorded load, and a 15% threshold. If the arms of one kind differ by more than the gap between kinds, the record says "inconclusive" and the row stays as it is.
- [The umbrella relies on `Mix.env() == :test` and a later refactor drops that arm] -> S6 tests the switch arm on its own, and the packages' suites test the `:test` arm.

## Migration Plan

1. Land D1 and D2 on Lagrange `main` and converge dev1.
2. Run the person task.
3. Edit the `resher` row in dev-server-host if the rule says so, and converge.

Rollback: revert the row line, which converge applies. D1 and D2 are compatible: a product without the switch behaves as before, and a row without `env` adds nothing to prepush.

## Open Questions

- Whether `FR-243`'s cluster or SCR-001's rootless containers serve loop tests long term is the budget change's call. This change only supplies figures.
