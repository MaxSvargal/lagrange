## Context

`Gatehouse.HeavyRun` holds a loopback port (default 47047,
`GATEHOUSE_HEAVY_PORT`) as its lock, so the kernel frees it when the
holder dies (`testing/FR-935`). Tenants get distinct ports
(`deployment/FR-243`), so two products' heavy runs never wait for each
other.

## Decisions

### D1. A second, host-wide port range

The host seats are ports from a fixed range outside every tenant
allocation (base `GATEHOUSE_HOST_HEAVY_PORT`, default 47000, seats two
apart, as the product seats are). A run takes its product port first and
the host seat second, and releases them in reverse, so no run holds a
host seat while it waits for its own product. Both locks die with the
process.

### D2. Opt-in by the host

With `GATEHOUSE_HOST_HEAVY_RUNS` unset nothing changes, so a developer
machine and a large host behave as today.

### D3. The product's own push gate

A product whose push gate is a script, not `mix gatehouse.run prepush`,
takes the seat through `mix gatehouse.heavy -- <script>`, which already
exists for hand-run Molecule scenarios.

## Risks

- A run that hangs holds the host seat for every product. The existing
  wait print names it, and the runs' own timeouts still apply.

## Amendment 2026-11-15: D3 on the loop host

`queue-heavy-runs-and-wait-on-them-by-id` (its D6) made `mix gatehouse.heavy -- CMD`
outside a heavy run an `enqueue` and a `wait`: the command runs in a unit of its own in
`heavy.slice`, and a stopped caller leaves it running or queued. A `lagrange-prepush`
unit that is cancelled or superseded (`deployment/FR-318`) would then leave its proof
holding the one host seat. So on the loop host the unit runs the product's gate through
`mix gatehouse.run prepush` when the host declares a bound, as it already does with a
queue set: the wrapper holds the product seat and then the host seat in the unit's own
process, the kernel frees both when the unit stops, and a product alias that takes no
seat of its own (RESHER's `mix prepush`) takes its turn. A product run by hand keeps
`mix gatehouse.heavy --`, and a queued run takes the host seat at admission
(`Gatehouse.HeavyRun.admit/1`). The bound reaches the loop's own units through
`~/.config/environment.d/60-lagrange-host-heavy.conf`, which the user manager reads.
