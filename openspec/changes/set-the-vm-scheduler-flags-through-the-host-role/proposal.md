## Why

The approved change `bound-the-schedulers-of-gate-and-test-vms` bounds
the VMs the loop starts: `testing/FR-1284` gives every child VM of a gate
`+S N:N` from `GATEHOUSE_SEATS`, and `coding-loop/FR-419` starts each
loop gate check and coder turn with that share and the busy-wait flags.
Three kinds of VM on the loop host stay outside it, because the
`loop_host` role starts them and sets neither variable:

- the `mix prepush` VMs `lagrange-prepush` starts (`deployment/FR-256`),
  with `PREPUSH_SEATS` 2 per repository;
- the `mix gatehouse.run` VMs `lagrange-lane-gate` starts
  (`deployment/FR-370`), with 2 seats per repository;
- the loop's own `run` and `watch` VMs, which read
  `~/.config/lagrange/loop.env`; on the loop host that file is empty.

With no `GATEHOUSE_SEATS`, `testing/FR-1284` counts one seat, so every
child VM of a prepush or a lane gate gets all 16 cores. MEASURED
2026-11-14 16:43 UTC on the loop host (16 cores): load 128.36 / 123.81 /
130.08, CPU pressure `some avg10` 73.82%, 55 `beam.smp` processes, of
which 7 carried `+sbwt none` on their command line; 3 `mix prepush` and
10 `gatehouse.run precommit` VMs were running (query in design.md).

Busy-wait off has not been measured alone. The one A/B on this host
(`docs/measurements/2026.md`, "From the VM schedulers of gates and
tests") changed `+S 2:2` and busy-wait together. Whether busy-wait off
alone helps is unmeasured; an A/B of it was started on the host on
2026-11-14 and this change waits for its result before the role turns
the flags on by default.

## What Changes

- Two `loop_host` variables: `lagrange_vm_seats` (default: the host's
  vCPU count) and `lagrange_vm_busy_wait` (`off`, the default once task
  1.2 accepts the A/B, writes `+sbwt none +sbwtdcpu none +sbwtdio none`;
  `default` writes nothing).
- The role writes them into `prepush.env` and `lane-gate-<repo>.env`;
  `lagrange-prepush` and `lagrange-lane-gate` pass them to their unit as
  `GATEHOUSE_SEATS` and `ERL_AFLAGS` through `--setenv`.
- The role writes the same two variables in a marked block of
  `~/.config/lagrange/loop.env`, which the loop's units already read, and
  keeps every line outside the block.
- The role writes no `+S`: the share stays the one `testing/FR-1284`
  derives from the seats, so the formula lives in one place.

## Non-Goals

- A scheduler bound on the top VM of a prepush or a lane gate. It is
  left at the VM default here; see design.md, Open Questions.
- Any change to `testing/FR-908`, `testing/FR-1284` or
  `coding-loop/FR-419`. They are approved and reused as written.
- Seat counts, slices or queue lengths of the entries.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-397`.

## Impact

- lagrange_host: the `loop_host` role's defaults, `prepush.env.j2`,
  `lane-gate.env.j2`, a new `vm_env.yml` task file, and the
  `lagrange-prepush` and `lagrange-lane-gate` entries.
- lagrange_loop: no code. `Lagrange.Loop.ServiceUnit` and
  `Lagrange.Loop.Watch` already read `loop.env` through
  `EnvironmentFile=-`.

## Consumers

- RESHER: the gates of its `.gatehouse.exs`, run by its prepush, lane
  gates and loops on the shared loop host, start
  child VMs on the seat share instead of 16 schedulers each, and its
  top VMs run with busy-wait off once the default is accepted.
  Cost: none in code.
  Escape hatch: `lagrange_vm_seats: 0` and `lagrange_vm_busy_wait: default`
  in the host's inventory, or `GATEHOUSE_VM_SCHEDULERS=off` from
  `testing/FR-1284`.
- Axonn, Reelsberry: no loop host of theirs runs this role today.
  Cost: none.
  Escape hatch: as for RESHER.
