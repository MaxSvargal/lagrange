---
status: draft
---

## Why

A product's operator console has no route unless an extension writes one. Axonn's console works
because the `lagrange_hosting` catch-all routes `admin.<base_domain>` to the slots' admin ports;
Reelsberry names only `lagrange_storage`, so `admin.reelsberry.com` reached nothing. The operator
added a site for it by hand to `/etc/caddy/sites/reelsberry.caddy`, and the next host converge
re-renders that file and drops it. The release already serves the console on each slot's
`port_base + 5` and reads its host from `LAGRANGE_ADMIN_HOST`, so the route is the one missing
piece, and it must come from the platform with the deploy.

## What Changes

- **Every row has an operator console host** (`deployment/FR-1940`): the allocated row carries
  `admin_host`, `admin.` and the row's first domain unless the row sets it. A row sets
  `admin_host` to another host name, or to `false` for no console route. Any other value is
  refused before any change, naming the row.
- **The host renders the console route from the row**: a tenant's site file gains a site for
  `admin_host` routing to both slots' `port_base + 5`, from one platform template. A catch-all
  part includes the same template, so `lagrange_hosting` no longer writes its own `@admin` route
  and one template owns the route.
- **The release reads the same host**: the platform role's `lagrange_admin_host` is the product's
  row's `admin_host`, so `LAGRANGE_ADMIN_HOST` and the route come from one value.

## Consumers

- Axonn: `ops/ansible/inventory/group_vars/all/products.yml` keeps its rows; the regenerated
  `ops/ansible/group_vars/all/allocation.yml` gains `admin_host: admin.axonn.io`, and the
  console route moves from lagrange_hosting's own text to the platform template with the same
  ports and settings. `ops/ansible/templates/axonn.env.j2` may read `lagrange_admin_host`.
  Cost: one `mix lagrange.host.playbook` run after the pin bump.
  Escape hatch: `admin_host: false` on a row drops the route; another host name moves it.
- Reelsberry: its row gains `admin.reelsberry.com` routed to `4205` and `4305`, which the
  operator now keeps by hand in `/etc/caddy/sites/reelsberry.caddy`.
  Cost: none past the regenerated allocation.
  Escape hatch: the same `admin_host` row key.

## Capabilities

### Modified Capabilities

- `deployment`: `deployment/FR-1940` (added).

## Impact

- lagrange_host: `lib/lagrange_host/allocation.ex`, `lib/lagrange_host/edge.ex`, the platform
  role's `admin-route.caddy.j2`, `tenant-site.caddy.j2`, `caddy_sites.yml` and defaults, and
  `test/host_edge_test.exs`, `test/host_allocation_test.exs`, the host fixture's `allocation.yml`.
- lagrange_hosting: `priv/ansible/edge/sandboxes.caddy.j2`.
- Host repos: `mix lagrange.host.playbook` writes `admin_host` into `allocation.yml`; a converge
  before regenerating stops on the stale allocation, as for any row change.

## Non-Goals

- Changing the console's ports, its endpoint or how it signs operators in.
- A product's env template: it moves to `lagrange_admin_host` where the platform renders the
  kernel's lines; a product template keeps working with its own line meanwhile.
- A product on a machine of its own with no `lagrange_tenants`: its Caddyfile keeps its routes.
