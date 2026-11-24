## ADDED Requirements

### Requirement: `monitoring-console/FR-032` - the console asks no one to sign in, and the host's basic auth stands in front

The console SHALL open every page to a request with no session and SHALL keep no operator, account or sign-in of its own; the server's serve row puts basic auth in front of the whole site. It SHALL answer no sign-in, sign-out or operator enrollment route. The machine ingest at `/observe/v1` SHALL keep refusing a batch without a known source token. The console's own migration SHALL leave its database with no operator row. It SHALL offer no way to add, enroll or revoke a source: it lists the machines the platform enrolled on its own (`observability/FR-024`).

#### Scenario: every page renders without a session {#monitoring-console/FR-032/S1}
- **GIVEN** an enrolled source `mac-<n>` and a request with no session cookie
- **WHEN** it opens `/`, `/machines`, `/machines/mac-<n>`, `/waiting`, `/changes`, `/gates`, `/spend`, `/delivery` and `/metrics`
- **THEN** each answers 200, and `/machines` shows `mac-<n>`

#### Scenario: no route answers a sign-in {#monitoring-console/FR-032/S2}
- **WHEN** a request with no session sends `GET /sign-in`, `POST /sign-in`, `DELETE /sign-out` or `GET /enroll?token=x`
- **THEN** each answers 404 and none sets a session key other than the CSRF token

#### Scenario: the ingest still refuses a post without its machine key {#monitoring-console/FR-032/S3}
- **WHEN** `POST /observe/v1/metrics` arrives with no `authorization` header, or with `Bearer not-a-token`
- **THEN** the console answers 401 and stores no batch
- **AND** the same post under an enrolled source's token answers 200

#### Scenario: the migration leaves no operator, and a fresh database migrates {#monitoring-console/FR-032/S4}
- **GIVEN** a database holding an operator with a token, a passkey, a passkey challenge and an audit event
- **WHEN** the console's migration `EmptyTheOperatorTables` runs
- **THEN** `operators`, `operator_tokens`, `operator_passkeys`, `operator_passkey_challenges` and `operator_audit_events` hold no row, and every other table keeps its rows
- **AND** a database created empty and migrated over the console's migration paths ends at the console migration's version with the five tables present and empty

## REMOVED Requirements

### Requirement: `monitoring-console/FR-007` - only an operator signs in, and the console adds no machine

**Reason**: the owner, 2026-11-24: "You may remove the accounts and the authentication from the Lagrange console entirely; on the server only basic auth stays." The serve row's basic auth guards the whole site, so the operator sign-in was a second login for the same person.

**Migration**: `monitoring-console/FR-032` (no sign-in, basic auth in front, the console still adds no machine).
