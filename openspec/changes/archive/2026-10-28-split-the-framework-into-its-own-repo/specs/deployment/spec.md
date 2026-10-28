## MODIFIED Requirements

### Requirement: `deployment/FR-010` — the edge does not start before the gate can answer

Caddy MUST NOT accept connections until the endpoint its `ask` directive queries
is answering. The ordering MUST be enforced by the service manager, not by the
order an operator types commands. Stopping, starting or restarting a platform
release during a deploy MUST NOT stop or restart the edge.

Evidence: [2026-10-08-stand-up-the-production-host](../../changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

The gate is `LagrangeWeb.InternalEndpoint`, bound to a loopback address by
`config/config.exs`, with `LagrangeWeb.InternalEndpoint.Guard` refusing to boot on
a routable address. The bind is the whole of its protection: Caddy has no
credential to present mid-handshake.

#### Scenario: a restart cannot reorder them {#deployment/FR-010/S1}

- **WHEN** the host is rebooted
- **THEN** the platform's serving unit is answering the ask endpoint before the
  edge accepts its first connection

#### Scenario: a platform that will not start does not produce a silent edge {#deployment/FR-010/S2}

- **WHEN** the platform's serving unit fails to start
- **THEN** the edge does not serve on `:443` with an unanswerable gate

#### Scenario: a deploy leaves the edge running {#deployment/FR-010/S3}

- **WHEN** a deploy starts the new release and stops the old one
- **THEN** the edge's process and its runtime routes are the same before and after

---
