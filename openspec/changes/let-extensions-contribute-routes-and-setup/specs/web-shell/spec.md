## ADDED Requirements

### Requirement: `web-shell/FR-431` — the web kit, admin kit and hosting bring their own routes and children

The web kit, the admin kit and lagrange_hosting SHALL each register a `Lagrange.Extension` that starts the processes they need and declares their public routes. A product that registers them SHALL start no kit or hosting process by hand and SHALL write no route for their endpoints beyond the one mount call.

#### Scenario: the kits' processes start without the product {#web-shell/FR-431/S1}
- **GIVEN** a product whose application starts no `LagrangeWeb.*` or `LagrangeAdminWeb.*` child
- **WHEN** it boots with the web kit and admin kit registered
- **THEN** the throttle counter, the identity announcement and the atlas feed are running

#### Scenario: hosting's public routes mount with the rest {#web-shell/FR-431/S2}
- **GIVEN** a product router that calls the extension mount once and hosting registered
- **WHEN** a request reaches `/gateway/v1/chat` and `/api/v1` with valid credentials
- **THEN** hosting's AI gateway and the web kit's API answer

### Requirement: `web-shell/FR-432` — an extension declares loopback-only routes

An extension MAY declare routes that SHALL be mounted only on the internal endpoint, with one call in the router that endpoint serves. A loopback route SHALL never be reachable on the public endpoint.

#### Scenario: the TLS ask is loopback only {#web-shell/FR-432/S1}
- **GIVEN** hosting registered and a product whose internal router calls the loopback mount
- **WHEN** a request for `/internal/tls/authorize` reaches the internal endpoint and the public endpoint
- **THEN** the internal endpoint answers it and the public endpoint returns 404

### Requirement: `web-shell/FR-433` — an extension declares endpoint plugs

An extension MAY declare plugs that a product's endpoint SHALL run, in registration order, before its router, with one call. A product SHALL need no plug of its own for framework behaviour.

#### Scenario: the cold-start plug runs from hosting {#web-shell/FR-433/S1}
- **GIVEN** hosting registered and a product endpoint that calls the plug mount and defines no cold-start plug
- **WHEN** a request reaches a stopped tenant application's host name
- **THEN** hosting's cold-start plug answers it as the product's plug did
