## Context

See proposal.md, Why. The fleet (`describe-the-host-fleet-in-one-file`, `deployment/FR-478`) derives every seat, forward and key of a host from one file; this change lets one row hold both roles rather than adding a second source of seats.

## Evidence

- `packages/lagrange_host/lib/lagrange_host/fleet.ex:274` on 476b6907b: `seats_of/2` gives a check row no seats and a loop row only the other rows whose role is `:check`, so a loop host never names itself.
- `packages/lagrange_host/lib/lagrange_host/fleet.ex:295` on 476b6907b: one prefix per host, `restrict` on a check host and the `git-shell` command on a loop host, for every client key.
- `packages/lagrange_host/lib/mix/tasks/host.fleet.ex:141` on 476b6907b: `mix host.fleet primary` sets the new primary to `:loop` and gives the old one the new one's role, whatever the new one held.
- `/etc/lagrange/mix.env` on 178, 2026-12-06: the role wrote `LAGRANGE_MIX_HOST="dev1@130.17.17.61"`; the orchestrator's stopgap names `gate@178.172.172.255` first, the shape this change derives.

## Decisions

- **D1. A role list, not a third role atom.** `[:loop, :check]` says what the row is in the two terms every reader already knows; `role?/2` answers both questions and a single atom keeps its meaning, so no fleet file changes.
- **D2. The row's own seats come first, the others in row order.** The owner's rule is "130 only when 178 is overloaded"; the shim already takes seats in the order the file names them and overflows to the next (`coding-loop/FR-1919`).
- **D3. The host reaches its own seats over ssh.** The seats belong to the row's `ssh` account; a direct run would need that account's rights. ssh keeps one path, one account and one key for every seat, and the derived peers already give the host its own known-hosts line.
- **D4. The prefix follows the client, not the host.** A client that routes runs to the row gets `restrict`, as on any check host; a client that only forwards keeps the `git-shell` command, as on any loop host. A single-role row derives exactly as before.
- **D5. `primary` onto a row already holding `:loop` changes no role.** The swap exists to make the new primary a loop row; a dual row already is one, and swapping would strip its `:check`.

## Risks / Trade-offs

- [A dual row's own fleet key is authorized with `restrict` on itself] -> the same access every router already has on a check host; the key is the host's own.
- [Hosts converge in any order] -> until the dual row converges, the stopgap mix.env or the old one stays; a run still lands on some seat.

## Forward review

### Related changes

- `describe-the-host-fleet-in-one-file`: extended; a row's role may be a list.
- `declare-the-git-primary-and-guard-its-forward-targets`: extended; a dual row may be the primary and the switch keeps its roles.

### Options

Two-way door: setting the row's role back to one atom and converging restores the previous derivation.

### Load and time budget

None new: derive stays one pass over the rows; a loop on the dual host now takes its own seats instead of 130's.

### Complexity

Derive: O(hosts x products) per host, as before.

### Resource bounds

None new: one more seats entry and one more authorized line on a dual row.

### Recursion and re-entry

None: a row in its own seats routes to itself over ssh once per run; the seat runs the gate, not the shim.

### Failure and degraded mode

When every own seat is busy the shim overflows to the next check host, as before; a refused role list stops the read naming the row, as any malformed row does.

### Security and tenancy

No new account or key: the dual row's own fleet key is admitted with `restrict`, the prefix every router already gets on a check host.

### Public interface

Fleet row `role` accepts `[:loop, :check]`; `LagrangeHost.Fleet.role?/2`. Compatible: a single atom derives as before.

### Observability

The shim's existing lines name the seat host of each run; `/etc/lagrange/mix.env` shows the order.

### Second and third step

Running the gate directly on a host's own seats without ssh, if the seat account and the loop accounts ever share rights.
