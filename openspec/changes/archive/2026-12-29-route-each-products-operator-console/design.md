## Context

`LagrangeHost.Allocation.rows/1` turns each declared row into the allocated row that
`allocation.yml`, the ledger and every site file read. The console's ports are fixed by the slot
layout (`port_base + 5`); its host name and its route were left to products.

Operator decision, 2026-12-03 (translated): "I think a routes list right away is better." This
replaced a first draft with one `admin_host` row key.

## Decisions

- D1. Routes are derived where the ports are: `Allocation` sets `routes` on the allocated row, so
  the ledger carries them to a tenant's own converge and the edge and the release read one list.
  Alternative rejected: deriving `admin.<domain>` in each template, copies that drift.
- D2. A route is `{name, hosts, port_offset}`: a lowercase name, host names checked with the
  existing `:host_name` type, an offset inside the slot (`Allocation.slot_width/0`). Declared
  routes replace the defaults whole, so leaving out `admin` drops the console and no `false`
  value is needed. `Edge.check/2` refuses a bad list before `mix lagrange.host.playbook` writes.
- D3. One template, `platform/templates/route.caddy.j2`, renders a route's `reverse_proxy` to both
  slots with the catch-all's settings, so a request survives a slot switch on every route. The
  tenant site renders it once per route in a site of its own; a catch-all part includes it
  matched by host inside its `https://` site for routes other than `web`, whose traffic its last
  `handle` already takes.
- D4. `slot.env.j2` writes `<NAME>_PORT` and `LAGRANGE_<NAME>_HOST` (the route's first host) per
  route, from `lagrange_routes` in the platform defaults: the row's routes, else `web` and
  `admin` from the PHX_HOST for a product with no row or a ledger row written before `routes`.

## Reuse record

Reused: `Allocation.row/1`, `Edge.check/2` and its `:host_name` type, the template lookup the
extension handles use, `caddy_sites.yml`'s per-file `caddy validate`. Looked at and not used: a
filter in `edge.py` (role filters do not load in the render tests), a new edge part for the
platform (a part is named by an extension in a row, and routes are every row's).

## Enforcement

`Edge.check/2` refuses bad routes before `mix lagrange.host.playbook` writes anything;
`caddy validate` refuses a site before any lands; `test/host_edge_test.exs` keys
`deployment/FR-1940/S1` to `S5`.
