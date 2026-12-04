## Why

On dev1 (130.17.17.61, 16 vCPU, load average 24-30) RESHER's full test
lane takes 2541 s for 5236 tests; the same suite takes 284 s on a MacBook.
dev1 is about 9x slower on the database-bound lanes and about 4x slower on
the browser and storage lanes. Its tests run on the system PostgreSQL 18,
with `fsync` and `synchronous_commit` on, on a disk that is 79% full. That
points at the test database, but nobody has measured it.

The host already declares the other choice and it never takes effect.
dev-server-host's `loop.yml` sets `RESHER_TEST_PG: container` in the
`resher` row's `env` (bd696f3, 2026-11-11). That selects RESHER's tmpfs
container with durability off. But the row's `env` reaches only the loop
unit (`deployment/FR-301`, `20-row-env.conf`). `lagrange-prepush` starts its
`systemd-run` unit with a fixed set of `--setenv` values
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:495-501`) and does not read
the row's env file. So every prepush on dev1 runs on the system cluster. The
e564bec4 log shows it: "PostgreSQL connections: free 352 of 400", while the
container allows 200.

A second fault blocks per-test configuration in a product. `Lagrange.Config`
(`lagrange_resource`) compiles its overlay only
`if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config)`.
Mix compiles a path or git dependency in `:prod` unless its entry says
`env:`. So a product outside the umbrella never sees a test's
`with_config/2` through `Lagrange.Config`. `testing/FR-056` already asks
for a switch the product turns on. `LagrangeApp.Config` has one;
`Lagrange.Config` does not. RESHER's change 207 waits on this: its largest
sync class, about 400 tests, needs per-test configuration.

## What Changes

- **A loop row's env reaches its prepush runs** (`deployment/FR-512`).
  - `lagrange-prepush` passes the variables of the repository row's env
    file into the prepush unit, the same values the loop unit reads.
  - The gate's own variables win over a row variable of the same name, and
    the log names each one it dropped.
- **One A/B prepush on dev1 decides the test database.**
  - Run the same RESHER tree with `RESHER_TEST_PG` unset (system cluster)
    and with `RESHER_TEST_PG=container` (tmpfs, `fsync` off), alternating
    ABAB at recorded load.
  - Record the result as a `MEASURED` row.
  - By the rule in design D3, the `resher` row in dev-server-host keeps or
    drops `RESHER_TEST_PG: container`, through `converge`.
  - The figures feed `deployment/FR-243`'s `test_database` role
    (`budget-each-loops-machine-share`, task 1.4).
- **`Lagrange.Config` honours the product's switch** (`testing/FR-056`,
  new S6).
  - The overlay is compiled in when the package is built for `:test`, or
    when the product's config sets `config :lagrange_resource, test_kit: true`.
  - Lookups reach the kit at run time, so they do not depend on build order.
  - `LagrangeTestKit.Switch.check!` refuses a kit case whose
    `Lagrange.Config` has no overlay, and names the line to add.

## Non-Goals

- Partitions, lanes and the test lane's budget. These belong to
  `partition-a-full-suite-by-its-seats-cores` and RESHER draft 175.
- The `test_database` role and its cluster: `deployment/FR-243`
  (`budget-each-loops-machine-share`, task 1.4). This change measures and
  hands over figures; it builds no cluster.
- Rootless Docker per account and the kit's containers: converge SCR-001.
- RESHER's move onto `LagrangeTestKit.Database` (RESHER change 151, task
  2.5) and its move onto the test kit (RESHER change 207).
- The web kit's own compile closure (`testing/FR-1088`,
  `make-the-test-kits-catch-a-products-faults`). This change reuses its
  fixture product shape and does not change it.
- Production hosts and deploys.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: `testing/FR-056` gains S6. A framework reader compiled as a
  product's dependency consults the overlay when the product's test
  config turns it on.
- `loop-host`: `deployment/FR-512` added. A loop row's env reaches its
  prepush runs.

## Consumers

- RESHER: `config/test.exs` gains `config :lagrange_resource, test_kit: true`
  after the pin bump. Its change 207, task 2.0, waits on this. Its prepush
  on dev1 then runs on the database its loop row declares.
- Axonn and Reelsberry: no change. The umbrella's `:test` build keeps the
  overlay, and rows without `env` add nothing to prepush.

Cost: one config line for each product that depends on `lagrange_resource`
as a package. Each product finds out when its first kit case raises.
Escape hatch: a product that wants no overlay leaves the switch off. A row
variable that must not reach prepush is renamed, or moved out of the row.

## Impact

- `packages/lagrange_resource/lib/lagrange/config.ex`,
  `packages/lagrange_test_kit/lib/lagrange_test_kit/switch.ex`, the
  umbrella's `config/test.exs` only if design D1's fallback is dropped, and
  CHANGELOG lines.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`
  and `templates/prepush.env.j2` (the row env path for each repository).
- dev-server-host `ops/ansible/inventory/group_vars/all/loop.yml`, the
  `resher` row, after the measurement.
- `docs/agents/measurements.md`: the A/B row.
- RESHER: change 207, task 2.0, waits on the pin that carries D1.
