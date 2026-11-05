## ADDED Requirements

### Requirement: `hosting/FR-002` - a sandbox crosses the gateway socket in a form both versions read

A sandbox SHALL cross the gateway socket, in a request and in a reply, as a map with string keys. The reader SHALL ignore a key it does not know and SHALL give a missing key the struct's default. A new field's default SHALL be what a peer without the field does. The client SHALL offer only its own wire version in `hello`, and the gateway SHALL accept its own version and the one before it. The gateway SHALL read a sandbox in either form at either version it accepts; the negotiated version SHALL pick only the form of its replies. When the gateway cannot serve the client's version, every request SHALL fail at once with an error naming both sides' versions, never `:bad_frame`, a timeout or a raised `KeyError`. The platform SHALL run each pinned ex_sandbox against every ex_sandbox ref its baseline table says a host may still run, in both directions.

#### Scenario: a field the gateway does not know {#hosting/FR-002/S1}
- **GIVEN** a version 3 sandbox map carrying a key the reader's struct lacks
- **WHEN** the gateway reads a `start` request holding it
- **THEN** its mechanism receives the sandbox without that key, and the client gets the mechanism's answer

#### Scenario: a field the client does not send {#hosting/FR-002/S2}
- **GIVEN** a version 3 sandbox map without a key the reader's struct has
- **WHEN** the gateway reads a `start` request holding it
- **THEN** its mechanism receives the sandbox with that field at its default

#### Scenario: a version the gateway does not speak {#hosting/FR-002/S3}
- **GIVEN** a gateway that speaks versions 2 and 1
- **WHEN** a version 3 client sends `hello` and then a request
- **THEN** the request returns `{:error, {:gateway_version, %{client: 3, gateway: [2, 1]}}}` without waiting for a timeout, and the client logs one line naming both and the gateway step, once for that refusal however often it reconnects

#### Scenario: the previous client against the pinned gateway {#hosting/FR-002/S4}
- **GIVEN** the pinned ex_sandbox's gateway, and a client from a ref the baseline table names, on a peer node
- **WHEN** the client runs `hello`, `provision`, `status`, `list_running` and `destroy` against a recording mechanism
- **THEN** each returns the mechanism's answer, and the mechanism receives each sandbox with every field the client set and the rest at their defaults

#### Scenario: the pinned client against the previous gateway {#hosting/FR-002/S5}
- **GIVEN** a gateway from a ref the baseline table names, on a peer node, and the pinned ex_sandbox's client
- **WHEN** the client runs the calls of S4
- **THEN** each returns the mechanism's answer, or, when that gateway does not speak the client's version, the named error of S3
