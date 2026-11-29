## ADDED Requirements

### Requirement: `platform/FR-333` — the kernel reads the tenant's domains and defaults the endpoint host

A `config_keys` row SHALL read `LAGRANGE_DOMAINS` and write `:lagrange_web_kit, :domains` as its comma-separated hosts, trimmed and lower-cased, without duplicates, in the given order. When `PHX_HOST` is unset or blank, the endpoint's `url` host SHALL be the first of them. A set `PHX_HOST` SHALL name the host.

#### Scenario: the first domain names the endpoint {#platform/FR-333/S1}
- **GIVEN** `LAGRANGE_DOMAINS=Reelsberry.com, www.reelsberry.com` and no `PHX_HOST`
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` runs
- **THEN** `:lagrange_web_kit, :domains` is `["reelsberry.com", "www.reelsberry.com"]`, and the endpoint's `url` is `[host: "reelsberry.com", port: 443, scheme: "https"]`

#### Scenario: a set PHX_HOST wins {#platform/FR-333/S2}
- **GIVEN** the same domains and `PHX_HOST=studio.reelsberry.com`
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` runs
- **THEN** the endpoint's `url` host is `studio.reelsberry.com`, and the domains are unchanged

### Requirement: `platform/FR-334` — the live socket accepts the tenant's listed domains and refuses every other origin

`LagrangeWebKit.Origin.listed?(origin, endpoint)` SHALL be true for the endpoint's own origin, and for an `https` origin on port 443 whose host is in `:lagrange_web_kit, :domains`. It SHALL be false for every other origin, including one without a scheme or host. When `LAGRANGE_DOMAINS` is set and the endpoint's configuration has no `check_origin`, the kernel's rows SHALL write `check_origin: {LagrangeWebKit.Origin, :listed?, [endpoint]}`. An endpoint that sets its own `check_origin` SHALL keep it. `Lagrange.Hosting.Routing.Origin.valid?/1` SHALL accept a listed domain as it accepts a configured platform origin. Nothing SHALL write `check_origin: false`.

#### Scenario: the apex, www and alias each connect {#platform/FR-334/S1}
- **GIVEN** an endpoint at `https://reelsberry.com` and domains `reelsberry.com`, `www.reelsberry.com` and `reelsberry.axonn.io`
- **WHEN** `Phoenix.Socket.Transport.check_origin/5` runs with the row's MFA for `https://reelsberry.com`, `https://www.reelsberry.com` and `https://reelsberry.axonn.io`
- **THEN** each connection is accepted

#### Scenario: an unlisted origin is refused {#platform/FR-334/S2}
- **GIVEN** the same endpoint and domains
- **WHEN** the check runs for `https://evil.example`, `http://www.reelsberry.com`, `https://shop.reelsberry.com` and an origin with no host
- **THEN** each connection is refused

#### Scenario: a product's own check is kept {#platform/FR-334/S3}
- **GIVEN** a product whose endpoint configuration sets `check_origin: {Lagrange.Hosting.Routing.Origin, :valid?, []}`, and `LAGRANGE_DOMAINS` set
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` runs
- **THEN** it writes no `check_origin` for that endpoint

#### Scenario: hosting's check accepts a listed domain {#platform/FR-334/S4}
- **GIVEN** domains `axonn.io` and `www.axonn.io`, no `DomainRegistration` for `www.axonn.io`, and no platform origin naming it
- **WHEN** `Lagrange.Hosting.Routing.Origin.valid?(URI.parse("https://www.axonn.io"))` runs
- **THEN** it returns `true`, and it returns `false` for `https://other.example`
