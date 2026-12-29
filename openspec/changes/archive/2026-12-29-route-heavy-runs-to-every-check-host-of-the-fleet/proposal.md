## Why

On 2026-11-20 a precommit on the workstation waited for a local heavy
seat, was routed to 130.17.17.61, which was busy, and waited there again,
while the check host 178.172.172.255 had 32 idle cores (MEASURED by the
orchestrator). Two causes:

- The workstation never saw 178. Its seats are the ones Lagrange's
  committed `.gatehouse.exs` names (`handback: [host: "dev1@130.17.17.61"]`,
  `./.gatehouse.exs:234`). `run-loop-checks-on-a-check-host` adds a host seats
  file, `/etc/lagrange/heavy-seats.exs` (`testing/FR-1437`), which a
  converge writes on a loop host, but nothing writes one on a workstation,
  and a workstation account cannot write under `/etc`.
- On equal expected finish times `Gatehouse.HeavyRun.Route.decide/4` takes
  the local seat, then the first remote seat in the list
  (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:53`). A new seat
  estimated from the local duration (`testing/FR-1438`) ties with every
  other idle remote, so the first one listed, 130, wins over an idle 178.

## What Changes

- **The fleet writes the workstation's seats** (`deployment/FR-484`).
  `mix host.fleet seats` writes `~/.config/lagrange/heavy-seats.exs` from
  the fleet (`deployment/FR-478`): each check host as a seat of each product
  it holds. A fleet `workstations` row (`name`, public `key`) is authorized
  with `restrict` on every check host, so the workstation can reach the
  seats it is given.
- **Gatehouse reads the user's seats file** (`testing/FR-1444`). With
  `GATEHOUSE_HEAVY_SEATS` unset and no `/etc/lagrange/heavy-seats.exs`,
  `Gatehouse.HeavyRun.Remote.seats/1` reads
  `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs`, else
  `~/.config/lagrange/heavy-seats.exs`, the same way.
- **A tie goes to the seat with the most free cores** (`testing/FR-1445`).
  Among remote seats with the same expected finish, the route takes the one
  whose report has the most CPUs above its load; the local seat still wins
  a tie with any remote seat.

## Capabilities

### Modified Capabilities

- `deployment`: adds `deployment/FR-484`.
- `testing`: adds `testing/FR-1444` and `testing/FR-1445`.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Fleet` (workstation rows, seats
  text), `mix host.fleet seats`.
- `packages/gatehouse`: `Gatehouse.HeavyRun.Remote.seats/1` (the file
  lookup `testing/FR-1437` adds), `Gatehouse.HeavyRun.Route.decide/4` (the
  tie order only).

## Non-Goals

- Choosing seats by anything but expected finish time first
  (`route-heavy-runs-to-the-seat-that-finishes-first`, `testing/FR-1347`).
- One capacity ledger or turn order across hosts
  (`share-one-capacity-ledger-across-a-hosts-loops`,
  `take-heavy-run-turns-across-a-hosts-products`): those order runs within a
  host, this picks among hosts.
- The workstation's `known_hosts`: its person's SSH setup.

## Overlap

- Builds on `run-loop-checks-on-a-check-host`: the seats file format and
  lookup of `testing/FR-1437` and the estimate of `testing/FR-1438`, unchanged.
  Task 1.2 waits for that change's task 1.2 to be in main, since the lookup
  it extends is that task's code.

## Consumers

- The orchestrator on the workstation (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex`): a lane precommit goes to an idle
  check host instead of queueing behind 130's loops.
  Cost: one `mix host.fleet seats` after the fleet changes.
  Escape hatch: `GATEHOUSE_LOCAL_ONLY=1`, or `GATEHOUSE_HEAVY_SEATS` naming
  another file.
- The coding loop on a loop host with two check hosts: a tie goes to the
  idle one instead of the first listed.
  Cost: none beyond the seat reports already sent.
  Escape hatch: the seats file's order still decides between seats with no
  `cpus` reported.
