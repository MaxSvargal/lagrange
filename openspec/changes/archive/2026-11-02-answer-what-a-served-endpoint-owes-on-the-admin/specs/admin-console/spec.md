## ADDED Requirements

### Requirement: `admin-console/FR-061` — the admin endpoint answers the platform's probes

`use LagrangeAdminKit.Endpoint` SHALL answer `GET` and `HEAD /health` (`platform/FR-094`) and
`/_lagrange/serving` (`deployment/FR-070`) with no wiring from the product. Neither SHALL read a session, check the
host, sign anyone in or say more than `LagrangeWeb.Plugs.Health` and `LagrangeWebKit.Serving` say.

#### Scenario: a visitor with no session on any host {#admin-console/FR-061/S1}
- **WHEN** `/health` is requested with no session, on the admin host and on another
- **THEN** it answers `200 ok` with `no-store`, no cookie and no request id

#### Scenario: the repo is down {#admin-console/FR-061/S2}
- **WHEN** `/health` is requested and the repo does not answer
- **THEN** it answers `503` naming the repo and no error detail

#### Scenario: under `force_ssl` behind the proxy {#admin-console/FR-061/S3}
- **WHEN** a build sets `force_ssl` with `rewrite_on: [:x_forwarded_proto]`, and a probe arrives with `x-forwarded-proto: https`, or on plain http to a loopback host, or on plain http to the admin host
- **THEN** the first two are answered, and the third is redirected to `https` with no body

## MODIFIED Requirements

### Requirement: `admin-console/FR-001` — the admin app is served on its own origin, and only there

The admin app SHALL be served only on the admin origin (`admin.axonn.io` in production, `admin.axonn.local` in dev). Its pages and live socket SHALL NOT answer on any customer origin, and customer pages SHALL NOT answer on the admin origin.

Its session cookie SHALL be host-only on the admin origin, `Secure`, `HttpOnly` and `SameSite=Strict`, signed and encrypted with keys of its own. Its live socket SHALL refuse a connection whose origin is not the admin origin. The kit SHALL hold both, whatever the product configures.

#### Scenario: an admin path on the customer origin is not found {#admin-console/FR-001/S1}

- **WHEN** an admin page's path is requested on the customer origin
- **THEN** the response is not an admin page

#### Scenario: a foreign origin cannot open the admin socket {#admin-console/FR-001/S2}

- **WHEN** a live socket connection to the admin app presents a customer origin
- **THEN** it is refused

#### Scenario: the cookie holds whatever the product configures {#admin-console/FR-001/S3}

- **WHEN** a product configures a `domain`, `same_site: "Lax"`, `secure: false` and `http_only: false`, or no session options at all
- **THEN** the cookie is host-only, `Secure`, `HttpOnly`, `SameSite=Strict`, signed and encrypted, and a configured key or salt stays as configured

#### Scenario: the socket's origin check cannot be turned off {#admin-console/FR-001/S4}

- **WHEN** a product sets `check_origin: false` on the admin endpoint
- **THEN** the product fails to compile, naming the setting

### Requirement: `admin-console/FR-013` — every admin response is hardened for a privileged origin

Every admin response SHALL carry:

- a content security policy that loads scripts only from the admin origin and forbids framing the admin (`frame-ancestors 'none'`);
- `Strict-Transport-Security`;
- `Cache-Control: no-store`, so no shared or back-button cache keeps a page of customer data;
- `Referrer-Policy: no-referrer`, so no admin URL leaks to a linked site;
- `X-Robots-Tag: noindex`.

Three answers come ahead of these headers and carry no page of customer data: the probes of `admin-console/FR-061`, which set `no-store` themselves; the static assets, which are cached; and the error page for a request body the parsers refuse.

#### Scenario: an admin page carries the headers {#admin-console/FR-013/S1}

- **WHEN** the sign-in page or any signed-in admin page is requested
- **THEN** the response carries each header above
