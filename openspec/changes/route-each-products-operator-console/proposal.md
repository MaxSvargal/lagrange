---
status: draft
---

## Why

A product's operator console has no route unless an extension writes one. Axonn's console works
because the `lagrange_hosting` catch-all
(`packages/lagrange_hosting/priv/ansible/edge/sandboxes.caddy.j2`) routes `admin.<base_domain>` to
the slots' admin ports, while the platform's
`packages/lagrange_host/priv/ansible/roles/platform/templates/tenant-site.caddy.j2` renders none;
Reelsberry names only `lagrange_storage`, so `admin.reelsberry.com` reached nothing. The operator
added a site for it by hand to `/etc/caddy/sites/reelsberry.caddy`, and the next host converge
re-renders that file and drops it. The release already serves the console on each slot's
`port_base + 5` and reads its host from `LAGRANGE_ADMIN_HOST`
(`packages/lagrange_kernel/lib/lagrange/platform_kernel.ex:141`), so the route is the missing piece,
and it must come from the platform with the deploy.

Operator decision, 2026-12-03 (translated): "I think a routes list right away is better." The
row declares a list of routes rather than one `admin_host` key.

## What Changes

- **Every row has routes** (`deployment/FR-1940`): the allocated row carries `routes`, a list of
  `{name, hosts, port_offset}`. A row that names none gets `web` on its domains at offset 0 and
  `admin` on `admin.` and its first domain at offset 5. A row that names routes gets exactly
  those, so it renames a host or leaves `admin` out by listing what it serves. A route outside
  its shape is refused before any change, naming the row.
- **The host renders every route from one template**: a tenant's site file holds one site per
  route, the extensions' handles inside `web`'s, each routing to both slots' `port_base +
  port_offset` from `platform/templates/route.caddy.j2`. A catch-all part includes the same
  template for its rows' routes other than `web`, so `lagrange_hosting` no longer writes its own
  `@admin` route.
- **The release reads the same routes**: `slot.env` gains `<NAME>_PORT` and
  `LAGRANGE_<NAME>_HOST` per route, so `ADMIN_PORT` and `LAGRANGE_ADMIN_HOST` come from the
  `admin` route the edge serves.

## Consumers

- Axonn: `ops/ansible/inventory/group_vars/all/products.yml` keeps its rows; the regenerated
  `ops/ansible/group_vars/all/allocation.yml` gains each row's default `routes`, and the console
  route for `admin.axonn.io` moves from lagrange_hosting's own text to the platform template with
  the same ports. `ops/ansible/templates/axonn.env.j2` may drop its `LAGRANGE_ADMIN_HOST` line,
  which `slot.env` now carries.
  Cost: one `mix lagrange.host.playbook` run after the pin bump.
  Escape hatch: `routes:` on a row replaces the defaults.
- Reelsberry: its row gains `admin.reelsberry.com` routed to `4205` and `4305`, which the
  operator now keeps by hand in `/etc/caddy/sites/reelsberry.caddy`.
  Cost: none past the regenerated allocation.
  Escape hatch: the same `routes:` row key.

## Capabilities

### Modified Capabilities

- `deployment`: `deployment/FR-1940` (added).

## Impact

- lagrange_host: `lib/lagrange_host/allocation.ex`, `lib/lagrange_host/edge.ex`, the platform
  role's `route.caddy.j2`, `tenant-site.caddy.j2`, `slot.env.j2`, `caddy_sites.yml` and
  defaults, `test/host_edge_test.exs`, `test/host_allocation_test.exs` and the host fixture's
  `allocation.yml`.
- lagrange_hosting: `priv/ansible/edge/sandboxes.caddy.j2`.
- A tenant's main site now carries the catch-all's slot-switch settings (`lb_try_duration`,
  `health_timeout`), since one template renders every route.
- Host repos: `mix lagrange.host.playbook` writes `routes` into `allocation.yml`; a converge
  before regenerating stops on the stale allocation, as for any row change.

## Non-Goals

- Changing the console's ports, its endpoint or how it signs operators in.
- Moving the frame, gallery or internal endpoints into `routes`: they stay the catch-all part's.
- A product on a machine of its own with no `lagrange_tenants`: its Caddyfile keeps its routes.
