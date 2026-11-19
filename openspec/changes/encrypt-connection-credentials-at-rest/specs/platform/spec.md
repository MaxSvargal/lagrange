## ADDED Requirements

### Requirement: `platform/FR-279` - a declared secret is stored encrypted, and a tampered value is refused

A value of an attribute a resource declares secret SHALL be stored encrypted
with an authenticated cipher under the platform key, with a fresh nonce per
write, so the database, a backup or a log of its rows SHALL NOT hold the
plaintext. A stored value that fails authentication, or was written under a
key the platform does not hold, SHALL be refused with an error naming the
resource and attribute and SHALL NOT be returned as garbage or as empty.

#### Scenario: the row holds no plaintext {#platform/FR-279/S1}
- **GIVEN** a fixture resource with secret attribute `api_key`
- **WHEN** a record is created with `api_key` "k-123" and its row is read with plain SQL
- **THEN** the column holds no "k-123", and two records with the same value hold different column values

#### Scenario: a flipped byte is refused {#platform/FR-279/S2}
- **GIVEN** the record of S1, with one byte of its stored `api_key` changed by SQL
- **WHEN** platform code reveals `api_key`
- **THEN** it gets an error naming the resource and `api_key`, and no value

### Requirement: `platform/FR-280` - a production release without the platform key does not start

A release running in production SHALL refuse to start when the platform
secret key is missing or is not 32 bytes, and its message SHALL name the
environment variable and how to make a key. Development and test SHALL
start with a fixed suite key, never a host's.

#### Scenario: no key, no start {#platform/FR-280/S1}
- **WHEN** a production boot check runs with the key variable unset
- **THEN** it fails with a message naming `LAGRANGE_SECRET_KEY` and `openssl rand -base64 32`

#### Scenario: a short key, no start {#platform/FR-280/S2}
- **WHEN** a production boot check runs with a key of 16 bytes
- **THEN** it fails, naming the variable and the required length

### Requirement: `platform/FR-281` - no action returns a secret, and platform code reveals it on record

No read, create, update or generic action SHALL return a declared secret's
value to any actor, and an attempt to load or select it SHALL be refused or
return it redacted. Platform code SHALL get the value only through one
reveal function, which SHALL emit a telemetry event naming the resource,
attribute, record id and caller module, and SHALL NOT include the value in
that event, a log line or an error.

#### Scenario: a read by the owner returns no value {#platform/FR-281/S1}
- **GIVEN** the record of `platform/FR-279/S1` in organization O
- **WHEN** an owner of O reads it through the resource's read action, selecting `api_key`
- **THEN** the result holds no "k-123"

#### Scenario: reveal is observable without the value {#platform/FR-281/S2}
- **WHEN** platform code reveals `api_key` of that record
- **THEN** it gets "k-123", one telemetry event names the resource, `api_key`, the record id and the caller, and no event, log line or metadata holds "k-123"

### Requirement: `platform/FR-282` - an operator rotates the platform key without losing a secret

An operator SHALL be able to rewrite every declared secret in every resource
of the product from the previous key to the current one with one command,
which finds the attributes by introspection. A value readable under neither
key SHALL be left unchanged and reported by resource and id. Running it again
SHALL change nothing.

#### Scenario: rotation rewrites and is idempotent {#platform/FR-282/S1}
- **GIVEN** two fixture resources with secrets written under key K1, and K2 configured as current with K1 as previous
- **WHEN** the operator runs the rotation twice
- **THEN** every value reveals under K2 alone, and the second run reports zero rewritten

#### Scenario: an unreadable value is reported, not destroyed {#platform/FR-282/S2}
- **GIVEN** one row written under a third key K3
- **WHEN** the rotation runs
- **THEN** that row is byte-identical afterwards and the report names its resource and id

### Requirement: `platform/FR-283` - a resource keeps a secret by declaration

A product SHALL make an attribute secret by naming it in its resource's
secret declaration, and SHALL write no cipher, key handling, policy or
redaction code for it. A declared secret that names no attribute of the
resource, or an attribute whose type cannot be encrypted, SHALL fail the
compile naming the resource and the attribute.

#### Scenario: a declaration alone encrypts {#platform/FR-283/S1}
- **GIVEN** a fixture resource whose only secret code is the declaration of `token` as a secret
- **WHEN** a record is created, read by an actor and revealed by platform code
- **THEN** the row holds no plaintext, the read holds no value, and the reveal returns it

#### Scenario: an unknown attribute fails the compile {#platform/FR-283/S2}
- **WHEN** a fixture resource declares secret `pasword` and has no such attribute
- **THEN** compiling it fails with a message naming the resource and `pasword`
