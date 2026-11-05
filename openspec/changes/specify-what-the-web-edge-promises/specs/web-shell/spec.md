## ADDED Requirements

### Requirement: `web-shell/FR-418` — every response carries nosniff and the policy asked for that request

An endpoint that plugs the framework's security headers SHALL send
`x-content-type-options: nosniff` on every response, and SHALL ask its
configured policy function for the `content-security-policy` on each
request, so a policy can differ per request. A header set before the plug
and not named by it SHALL be kept. An option the plug does not know SHALL
be refused when the endpoint is built.

#### Scenario: nosniff with nothing configured {#web-shell/FR-418/S1}
- **WHEN** a response passes the plug configured with no options
- **THEN** it carries `nosniff` and no `content-security-policy`

#### Scenario: the policy is asked per request {#web-shell/FR-418/S2}
- **WHEN** the plug is configured with a policy function and an extra header
- **THEN** the response carries the policy that function answered, the extra header and `nosniff`

#### Scenario: an unknown option {#web-shell/FR-418/S3}
- **WHEN** the plug is built with an option it does not know
- **THEN** building it raises an argument error

### Requirement: `web-shell/FR-419` — a socket accepts only its endpoint's own origin

The framework's origin check SHALL accept an origin with the endpoint's
scheme, host and port, comparing scheme and host without case and treating
a scheme's default port as absent. It SHALL refuse any other scheme, host
or port, and an origin with no scheme.

#### Scenario: the endpoint's own origin {#web-shell/FR-419/S1}
- **WHEN** an endpoint at `https://app.test` checks `https://APP.test` and `https://app.test:443`
- **THEN** both are accepted

#### Scenario: another origin {#web-shell/FR-419/S2}
- **WHEN** the same endpoint checks `http://app.test`, `https://other.test`, `https://app.test:8443` and an origin with no scheme
- **THEN** each is refused

### Requirement: `web-shell/FR-420` — the certificate endpoint refuses to start beyond loopback

The endpoint that answers the TLS proxy's certificate question carries no
authentication, so its start SHALL fail unless it binds `127.0.0.1` or
`::1`, with a message naming the address it would have bound and how to
fix it.

#### Scenario: a public bind {#web-shell/FR-420/S1}
- **WHEN** the endpoint is configured to bind `0.0.0.0`
- **THEN** its start raises naming `{0, 0, 0, 0}` and the loopback addresses to use

#### Scenario: a loopback bind {#web-shell/FR-420/S2}
- **WHEN** the endpoint is configured to bind `127.0.0.1` or `::1`
- **THEN** the configuration passes unchanged
