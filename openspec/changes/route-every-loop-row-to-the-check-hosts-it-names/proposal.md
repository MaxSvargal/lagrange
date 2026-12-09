## Why

`LagrangeHost.Fleet` gives a loop row a route to every check row that shares one of its products (`seats_of/2`, `packages/lagrange_host/lib/lagrange_host/fleet.ex:292` on c0e1f7a194). A shared product name is not the owner's decision about where a loop's runs go: on 217 it sent every heavy run of the Axonn loops to a host of another project, which refused them for two days (`## Evidence`). c0e1f7a194 added an optional `checks:` list (`deployment/FR-2201/S5`); a row that omits it still falls back to the product match, so the next row added by hand repeats the fault. Nothing in the fleet records the owner's rule that a host must never serve a product, so converge cannot refuse it either.

## Evidence

- 2026-12-07..09, loop host 217.194.148.240: the fleet file gave `loop-217` and `dev1` the product `lagrange`, so `derive/2` named `dev1@130.17.17.61` as 217's only check host and wrote it to `/etc/lagrange/mix.env` as `LAGRANGE_MIX_HOST`. Every routed run from 217 ended with `Permission denied (publickey)` from 130 for two days: dev1 never authorized 217's fleet key.
- Owner rule, 2026-11-22 (chat): dev1 belongs to another project and is never a seat, hand-back, loop or deploy host of this one; its Lagrange copy is a git peer only.
- c0e1f7a194 ("Let a fleet loop row name the check hosts it routes to"): `checks` filters the product match when present; `Map.get(me, :checks, [&1.name])` keeps the old match when absent.
- The route is computed three times with three filters: `seats_of/2`, `forwarders/3` (which calls `seats_of/2` for every row) and `clients/2`, and `prefix/3` calls `seats_of/2` again per client; a fourth reader would add a fourth copy.

## What Changes

- **`deployment/FR-2234`: every loop row names its check hosts.** A row holding `:loop` SHALL carry `checks`, a non-empty list of check row names; the fleet read refuses a loop row without it, with an empty list, or naming a row that is not a check row or shares none of its products, naming the row. Seats, `check_hosts` and the routers' `authorized` lines come from `checks` alone; a shared product creates no route.
- **`deployment/FR-2235`: the fleet records the hosts a product must never reach.** A fleet-level `forbidden: %{product => [row name or ssh address]}`. The read refuses a loop row whose `checks` names a forbidden host of one of its products; derive and converge refuse when any derived seat, check host, forward, forward target or authorized line would join a forbidden host to that product, naming the product, the host and the derived key.
- **One route computation.** A pure `LagrangeHost.Fleet.Route` builds, once per fleet, each row's seats, the clients and their kind (router or forwarder) of each row, and each product's chain; `seats_of/2`, `forwarders/3`, `clients/2`, `prefix/3`, `check_hosts/2` and `seats/2` read it. No behaviour change beyond the two requirements.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2234` and `deployment/FR-2235` (added), narrowing `deployment/FR-2201` (its optional `checks` becomes required for a loop row) and extending `deployment/FR-478`.

## Non-Goals

- A per-row `not_for:` list: one fleet-level table keeps the owner's rules in one place a reviewer reads (design D2).
- Rewriting the fleet files of the host repositories: the orchestrator adds `checks` to each loop row and `forbidden` to 217's fleet when this lands (task 3.2).
- A route to a host outside the fleet file: hand-set `lagrange_loop_check_hosts` stays refused by `deployment/FR-2045`'s rule for fleet hosts.

## Metric

- Runs of a loop host routed to a check host its row does not name: on 217, every run from 2026-12-07 to 2026-12-09; after, none (counted from `/etc/lagrange/mix.env` against the fleet file at each converge).

## Impact

- `packages/lagrange_host`: `LagrangeHost.Fleet` (row check, `derive/2`), new `LagrangeHost.Fleet.Route`, `mix host.fleet add` (asks for `--checks` on a loop row), the fleet tests.
- Host repositories: each fleet file's loop rows gain `checks`; 217's fleet gains `forbidden: %{"lagrange" => ["dev1"], "axonn" => ["dev1"], "reelsberry" => ["dev1"]}`.

## Consumers

- Each host repository's `ops/fleet.exs`, read by `mix host.converge`: a loop row without `checks` is refused on the next converge, naming the row and the fix.
  - Cost: one line per loop row.
  - Escape hatch: none; the refusal names the line to add.
