## Context

`LagrangeHost.Allocation.rows/1` turns each declared row into the allocated row that
`allocation.yml`, the ledger and every site file read. The console's ports are fixed by the slot
layout (`ADMIN_PORT = port_base + 5` in `slot.env.j2`); only its host name and its route were
left to products.

## Decisions

- D1. The host is derived where the ports are: `Allocation` sets `admin_host` on the allocated
  row, so the ledger carries it to a tenant's own converge and the edge and the release read one
  value. Alternative rejected: deriving `admin.<domain>` in each template, two copies that drift.
- D2. The row key is `admin_host`, a host name or `false`, named after `LAGRANGE_ADMIN_HOST`.
  `LagrangeHost.Edge.check/2` declares it beside the other row keys and checks its value with the
  existing `:host_name` type, so a row carries no Caddy text.
- D3. One template, `platform/templates/admin-route.caddy.j2`, renders the matcher and the
  `reverse_proxy` to both slots with the catch-all's settings (`lb_try_duration` keeps a request
  through a slot switch). The tenant site renders it in a site block of its own, so the console
  host serves the console only; a catch-all part includes it inside its `https://` site, which
  keeps its on-demand certificate as before. `caddy_sites.yml` passes the template's path as
  `lagrange_edge_admin_route`.
- D4. `lagrange_admin_host` falls back to `admin.` and the PHX_HOST for a product with no row,
  and for a ledger row written before `admin_host` existed.

## Reuse record

Reused: `Allocation.row/1`, `Edge.check/2` and its `:host_name` type, the template lookup the
extension handles use, `caddy_sites.yml`'s per-file `caddy validate`. Looked at and not used: a
filter in `edge.py` (role filters do not load in the render tests), a new edge part for the
platform (a part is named by an extension in a row, and the console is every row's).

## Enforcement

`Edge.check/2` refuses a bad `admin_host` before `mix lagrange.host.playbook` writes anything;
`caddy validate` refuses a site before any lands; `test/host_edge_test.exs` keys
`deployment/FR-1940/S1` to `S5`.
