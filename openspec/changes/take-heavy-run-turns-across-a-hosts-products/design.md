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
