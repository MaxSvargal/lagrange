## ADDED Requirements

### Requirement: `deployment/FR-1940` - every tenant's routes come from its row

A tenant's allocated row SHALL carry `routes`, a list of `{name, hosts, port_offset}`: the list
its declared row sets, else `web` on its domains at offset 0 and `admin` on `admin.` and its
first domain at offset 5. A declared route SHALL hold a unique lowercase name, one host name or
more and an offset inside the slot, and any other value SHALL be refused before any change,
naming the row. The host's converge SHALL render each route to both slots' `port_base +
port_offset` from one platform template: in a site of its own in the tenant's site file, or,
for routes other than `web`, inside the site of the catch-all part the row names. No edge part
SHALL write a console route of its own. The slot's environment SHALL carry each route's
`<NAME>_PORT` and `LAGRANGE_<NAME>_HOST` from the same list.

#### Scenario: a row's console is routed by default {#deployment/FR-1940/S1}
- **GIVEN** `shop` declares `shop.example` and `www.shop.example` at index 1 and no `routes`
- **WHEN** the host converges
- **THEN** `shop.caddy` holds a site `admin.shop.example` routing to `127.0.0.1:4205` and `127.0.0.1:4305` with the serving path, and Caddy validates it before it lands

#### Scenario: a row renames a host or leaves admin out {#deployment/FR-1940/S2}
- **WHEN** `shop` sets `routes` to `web` and `admin` on `console.shop.example`, or to `web` alone
- **THEN** the console site is `console.shop.example`, or `shop.caddy` holds the `web` site alone

#### Scenario: routes outside their shape are refused {#deployment/FR-1940/S3}
- **WHEN** `shop` sets a route host to `admin.shop.example { respond 200 }`, an offset of 6, or one name twice
- **THEN** `mix lagrange.host.playbook` writes nothing and names `shop`

#### Scenario: a catch-all row's routes come from the same template {#deployment/FR-1940/S4}
- **WHEN** `demo`'s row names `lagrange_hosting`
- **THEN** `demo-lagrange_hosting.caddy` holds the platform's route for `admin.demo.example` once, and none when `demo`'s routes leave `admin` out

#### Scenario: the release reads the routed host and port {#deployment/FR-1940/S5}
- **WHEN** `shop` converges as the host's tenant or from the host repo
- **THEN** its slot environment holds `ADMIN_PORT=4205` and `LAGRANGE_ADMIN_HOST` from `shop`'s `admin` route, none when the route is left out, and `admin.` and the PHX_HOST for a product with no row
