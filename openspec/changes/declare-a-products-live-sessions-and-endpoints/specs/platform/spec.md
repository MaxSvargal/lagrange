## ADDED Requirements

### Requirement: `platform/FR-327` — a product declares its extra endpoints

The product declaration SHALL accept an `endpoints` section. Each entry SHALL name an endpoint module, its OTP app, a port variable with a default, and a host taken either from a label on the base domain or from a variable. `Lagrange.Product.Runtime.config/2` SHALL write the endpoint's `url`, `http` and `server` once its host resolves, and SHALL write nothing for it before. The web kit's extension SHALL start each endpoint whose host is set. It SHALL log one warning naming the host's variable for each endpoint whose host is unset. The shape check SHALL NOT report a declared endpoint.

#### Scenario: a base-domain endpoint gets its rows {#platform/FR-327/S1}
- **GIVEN** a product declaring `endpoint Acme.GalleryEndpoint, port: {"GALLERY_PORT", 4004}, host: {:base_domain, "gallery"}`, with `LAGRANGE_BASE_DOMAIN=acme.test` set and `GALLERY_PORT` unset
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` runs
- **THEN** it writes `Acme.GalleryEndpoint` with `url: [host: "gallery.acme.test", port: 443, scheme: "https"]`, `http: [ip: {127, 0, 0, 1}, port: 4004]` and `server: true`

#### Scenario: an endpoint without its host is not started {#platform/FR-327/S2}
- **GIVEN** a product declaring an endpoint whose host is `{:variable, "LAGRANGE_ADMIN_HOST"}`, with the variable unset
- **WHEN** `LagrangeWeb.Extension.children/1` runs
- **THEN** it returns no child for that endpoint and logs one warning naming `LAGRANGE_ADMIN_HOST`

### Requirement: `platform/FR-328` — an isolated endpoint never starts on the product's origin

An endpoint declared `isolated: true` SHALL NOT start when its origin is unset or equals the product's main endpoint's origin, comparing scheme, host and port. The refusal SHALL name both endpoints and the origin.

#### Scenario: an isolated endpoint on the main origin {#platform/FR-328/S1}
- **GIVEN** an isolated endpoint and the main endpoint both configured at `http://localhost:4000`
- **WHEN** `LagrangeWeb.Extension.children/1` runs
- **THEN** it raises naming both endpoints and `http://localhost:4000`

#### Scenario: origins that differ by port alone {#platform/FR-328/S2}
- **GIVEN** the isolated endpoint at `http://localhost:4002` and the main endpoint at `http://localhost:4000`
- **WHEN** `LagrangeWeb.Extension.children/1` runs
- **THEN** it returns the isolated endpoint as a child
