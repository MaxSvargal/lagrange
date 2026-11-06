## ADDED Requirements

### Requirement: `web-shell/FR-431` - every shell pipeline sends a content security policy

Each pipeline `shell_pipelines/1` defines SHALL set a
`content-security-policy` on the response when none is set yet, so every
page served through any of them carries one, whichever of them a route
pipes through first. A policy already on the response, such as one an
endpoint's `LagrangeWebKit.SecurityHeaders` set ahead of the router, SHALL
be kept as it is.

The default policy SHALL load scripts only from the endpoint's own and
static origins and by the hash of each inline script the shell's root
layout renders; its `script-src` SHALL hold neither `'unsafe-inline'` nor
`'unsafe-eval'`. It SHALL refuse plugins and keep `base-uri`,
`frame-ancestors` and `form-action` to the page's own origin.

A product SHALL extend the default by naming a function in
`shell_pipelines(csp:)`, asked on each request, that answers sources per
directive. Its sources SHALL be added to the default's for that directive,
and a directive the default lacks SHALL be added.

#### Scenario: every pipeline sends the default {#web-shell/FR-431/S1}
- **GIVEN** a router that calls `shell_pipelines()` with no `csp:`
- **WHEN** a request passes through any one of its pipelines alone, including one that halts the request
- **THEN** the response carries the default policy exactly once

#### Scenario: every mounted page carries it {#web-shell/FR-431/S2}
- **GIVEN** that router with `lagrange_routes()` and `lagrange_screens()`
- **WHEN** a `GET` reaches any route either of them mounts through a shell pipeline
- **THEN** the response carries the default policy, whatever its status

#### Scenario: inline scripts run by hash, nothing else inline {#web-shell/FR-431/S3}
- **GIVEN** a page rendered in the shell's root layout with a client scope
- **WHEN** the response is read
- **THEN** the base64 SHA-256 of every `<script>` without `src` is a `script-src` source, and `script-src` holds neither `'unsafe-inline'` nor `'unsafe-eval'`

#### Scenario: a product extends the default {#web-shell/FR-431/S4}
- **GIVEN** `shell_pipelines(csp: {M, :extra, []})` where `M.extra/0` answers `frame-src https://frames.example` and `script-src 'sha256-X'`
- **WHEN** a page is served
- **THEN** `frame-src` is `https://frames.example`, and `script-src` holds every default source and `'sha256-X'`

#### Scenario: an endpoint's own policy wins {#web-shell/FR-431/S5}
- **GIVEN** an endpoint that plugs `LagrangeWebKit.SecurityHeaders` with its own `csp:` ahead of the router
- **WHEN** a page is served through a shell pipeline
- **THEN** the response carries only the endpoint's policy
