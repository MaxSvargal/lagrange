## ADDED Requirements

### Requirement: `platform/FR-284` - each logged outside call leaves one entry, even when its caller rolls back

An outside call made through the platform's call path with a log context
SHALL leave exactly one exchange entry, with the organization, the
references the context names (connection, message), the operation, a
summary of request and response bounded in size, the duration and the
outcome (success, or the failure's kind). The entry SHALL be kept when the
transaction around the call rolls back. A call without a log context SHALL
leave no entry.

#### Scenario: a refused call is recorded {#platform/FR-284/S1}
- **GIVEN** a stub provider that answers 422 with a JSON error body
- **WHEN** platform code calls it with a log context naming organization O, connection C and message M
- **THEN** one entry exists in O for C and M with outcome `refused`, the status, the error body's text and a duration

#### Scenario: a rollback keeps the entry {#platform/FR-284/S2}
- **WHEN** the call of S1 is made inside a transaction that then rolls back
- **THEN** the entry of S1 still exists

#### Scenario: no context, no entry {#platform/FR-284/S3}
- **WHEN** the same call is made without a log context
- **THEN** no entry is written and the result equals that of S1

### Requirement: `platform/FR-285` - no secret reaches an entry in any form

An entry SHALL NOT hold a secret value the log context names, in its plain,
URL-encoded, Base64 or HTTP Basic form, nor the value of a header or body
key the platform treats as sensitive, in JSON, form or query encoding. A
masked value SHALL be replaced by one marker, and the rest of the summary
SHALL stay readable.

#### Scenario: a secret in every encoding is masked {#platform/FR-285/S1}
- **GIVEN** secret "p@ss w0rd/1" named in the log context
- **WHEN** a call sends it in a query string, a form body, a JSON body, a Basic header and a Base64 field
- **THEN** the entry holds none of the five encodings and holds the marker in each place

#### Scenario: sensitive keys are masked without being named {#platform/FR-285/S2}
- **WHEN** a call sends header `X-Api-Key`, JSON key `password` and query key `token` with values the context does not name
- **THEN** the entry holds the marker for each value and keeps every other header and key

#### Scenario: masking is total over generated input {#platform/FR-285/S3}
- **WHEN** the redactor runs over generated bodies that embed generated secrets in the forms of S1
- **THEN** no output holds any of the secrets in any of those forms

### Requirement: `platform/FR-286` - the failure a caller sees and the platform's log are masked too

When a logged call fails, the error returned to the caller and every log
line the call path writes SHALL be masked as entries are, so a product that
stores or prints the error SHALL NOT leak a secret the log context named.

#### Scenario: an error carrying the credential is masked {#platform/FR-286/S1}
- **GIVEN** a stub that answers 401 and echoes the request's Authorization header in its body
- **WHEN** platform code calls it with a log context naming the credential and inspects the returned error
- **THEN** the inspected error and the captured log hold the marker and not the credential

### Requirement: `platform/FR-287` - members read their organization's entries, and old entries expire

A member of an organization SHALL read its entries for one connection or
one message, newest first and a page at a time. Nobody SHALL read another
organization's entries. Entries SHALL be removed after a retention age the
environment configures, by a declared prune (`platform/FR-026`).

#### Scenario: entries of a message, in order {#platform/FR-287/S1}
- **GIVEN** three entries for message M in organization O
- **WHEN** a member of O reads the entries for M
- **THEN** they get the three, newest first

#### Scenario: another organization reads nothing {#platform/FR-287/S2}
- **WHEN** a member of organization P reads the entries for M of O by M's id
- **THEN** they get none

### Requirement: `platform/FR-288` - a product logs an outside call with one option

A product SHALL get a redacted, rollback-proof exchange entry by passing a
log context to the platform's call path, naming the organization, its
references and its secrets, and SHALL write no logging, masking or
transaction code for it. A product's own masking rule SHALL be addable by
naming extra sensitive keys in the context.

#### Scenario: a fixture provider logs by option {#platform/FR-288/S1}
- **GIVEN** a fixture product adapter whose only logging code is the log context on its call, with extra sensitive key `pin`
- **WHEN** it calls a stub sending `pin` and a named secret
- **THEN** one entry exists, masking both
