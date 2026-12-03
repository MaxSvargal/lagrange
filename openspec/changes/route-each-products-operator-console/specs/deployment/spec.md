## ADDED Requirements

### Requirement: `deployment/FR-1940` - every tenant's operator console is routed from its row

A tenant's allocated row SHALL carry `admin_host`: the value its declared row sets, else `admin.`
and its first domain. A declared `admin_host` SHALL be a host name or `false`, and any other
value SHALL be refused before any change, naming the row and the key. The host's converge SHALL
render, beside the routes of `deployment/FR-229` and `deployment/FR-236`, one route from
`admin_host` to both slots' `port_base + 5`, from one platform template: in a site of its own in
the tenant's site file, or inside the site of the catch-all part the row names. A row whose
`admin_host` is `false` SHALL render no console route. No edge part SHALL write a console route
of its own. The `LAGRANGE_ADMIN_HOST` the platform renders for the tenant's release SHALL be the
same `admin_host`.

#### Scenario: a row's console is routed by default {#deployment/FR-1940/S1}
- **GIVEN** `shop` declares `shop.example` and `www.shop.example` at index 1 and no `admin_host`
- **WHEN** the host converges
- **THEN** `shop.caddy` holds a site `admin.shop.example` routing to `127.0.0.1:4205` and `127.0.0.1:4305` with the serving path, and Caddy validates it before it lands

#### Scenario: a row names or turns off its console host {#deployment/FR-1940/S2}
- **WHEN** `shop` sets `admin_host` to `console.shop.example`, or to `false`
- **THEN** the console site is `console.shop.example`, or `shop.caddy` holds no console route

#### Scenario: an admin_host outside its type is refused {#deployment/FR-1940/S3}
- **WHEN** `shop` sets `admin_host` to `admin.shop.example { respond 200 }`
- **THEN** `mix lagrange.host.playbook` writes nothing and names `shop` and `admin_host`

#### Scenario: a catch-all row's console comes from the same template {#deployment/FR-1940/S4}
- **WHEN** `demo`'s row names `lagrange_hosting`
- **THEN** `demo-lagrange_hosting.caddy` holds the platform's console route for `admin.demo.example` once, and none when `admin_host` is `false`

#### Scenario: the release reads the routed host {#deployment/FR-1940/S5}
- **WHEN** `shop` converges as the host's tenant or from the host repo
- **THEN** `lagrange_admin_host` is `shop`'s row's `admin_host`, empty for `false`, and `admin.` and the PHX_HOST for a product with no row
