## ADDED Requirements

### Requirement: `web-shell/FR-434` - every shell pipeline sends a content security policy

Each pipeline `shell_pipelines/1` defines SHALL set the default policy
on the response when it has no policy yet, so every page served through
any of them carries one, whichever of them a route pipes through first.
By default it SHALL be sent as `content-security-policy-report-only`, so
a page loads as it did and the browser only reports what the policy
would refuse. A product that names `shell_pipelines(enforce_csp: true)`
SHALL get the same policy as `content-security-policy` instead. A policy
already on the response in either header, such as one an endpoint's
`LagrangeWebKit.SecurityHeaders` set ahead of the router, SHALL be kept
as it is.

The default policy SHALL load scripts only from the endpoint's own and
static origins and by the hash of each inline script the shell's root
layout renders; its `script-src` SHALL hold neither `'unsafe-inline'` nor
`'unsafe-eval'`. It SHALL refuse plugins and keep `base-uri`,
`frame-ancestors` and `form-action` to the page's own origin.

A product SHALL extend the default by naming a function in
`shell_pipelines(csp:)`, asked on each request, that answers sources per
directive. Its sources SHALL be added to the default's for that directive,
and a directive the default lacks SHALL be added.

#### Scenario: every pipeline reports the default {#web-shell/FR-434/S1}
- **GIVEN** a router that calls `shell_pipelines()` with no `csp:` and no `enforce_csp:`
- **WHEN** a request passes through any one of its pipelines alone, including one that halts the request
- **THEN** the response carries the default policy exactly once, as `content-security-policy-report-only`, and no `content-security-policy` holds it

#### Scenario: every mounted page carries it {#web-shell/FR-434/S2}
- **GIVEN** that router with `lagrange_routes()` and `lagrange_screens()`
- **WHEN** a `GET` reaches any route either of them mounts through a shell pipeline
- **THEN** the response carries the default policy as `content-security-policy-report-only`, whatever its status

#### Scenario: inline scripts run by hash, nothing else inline {#web-shell/FR-434/S3}
- **GIVEN** a page rendered in the shell's root layout with a client scope
- **WHEN** the response is read
- **THEN** the base64 SHA-256 of every `<script>` without `src` is a `script-src` source, and `script-src` holds neither `'unsafe-inline'` nor `'unsafe-eval'`

#### Scenario: a product extends the default {#web-shell/FR-434/S4}
- **GIVEN** `shell_pipelines(csp: {M, :extra, []})` where `M.extra/0` answers `frame-src https://frames.example` and `script-src 'sha256-X'`
- **WHEN** a page is served
- **THEN** `frame-src` is `https://frames.example`, and `script-src` holds every default source and `'sha256-X'`

#### Scenario: an endpoint's own policy wins {#web-shell/FR-434/S5}
- **GIVEN** an endpoint that plugs `LagrangeWebKit.SecurityHeaders` with its own `csp:` ahead of the router
- **WHEN** a page is served through a shell pipeline
- **THEN** the response carries only the endpoint's policy, and no `content-security-policy-report-only`

#### Scenario: a product enforces the default {#web-shell/FR-434/S6}
- **GIVEN** a router that calls `shell_pipelines(enforce_csp: true)` and `lagrange_routes(layouts:)`
- **WHEN** a request passes through any one of its pipelines alone, `:lagrange_layouts` included
- **THEN** the response carries the default policy exactly once, as `content-security-policy`, and no `content-security-policy-report-only`
