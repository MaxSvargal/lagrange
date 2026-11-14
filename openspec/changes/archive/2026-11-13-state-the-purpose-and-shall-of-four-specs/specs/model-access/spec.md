## MODIFIED Requirements

### Requirement: `015-FR-005` — a credential value has nowhere to travel

No caller outside this domain SHALL obtain a credential's secret.

The three public domain-module functions each **project the one field they need out of the
record and discard the rest**; the record itself is never returned and never inspected
whole. This is a stronger guarantee than "callers should not read it", and it is why
`credential_problem/2` returns a purpose-built struct carrying three facts — provider,
status, and a sentence — rather than the credential.

`CredentialProblem` carries no secret **and no credential id**, because it crosses into
operator-facing messages, which is precisely the surface this requirement exists to keep a
credential value off.

#### Scenario: no public function returns a credential record {#model-access/015-FR-005/S1}

- **WHEN** any of the three `Lagrange.ModelAccess` domain-module functions is called
- **THEN** the returned value contains no secret, no encrypted secret, and no credential id
- **AND** the credential record is not returned and not inspected whole

### Requirement: `model-access/FR-005` — attribution is stored, never traversed

`tenant_ref` SHALL be an opaque string, not a relationship. A foreign key into tenant data would
make the row unreadable exactly when it is most needed: after the thing it points at is
gone.

#### Scenario: a credential remains readable after its tenant is gone {#model-access/FR-005/S1}

- **WHEN** the tenant a `tenant_ref` names no longer exists
- **THEN** the credential row is still readable
- **AND** no foreign key prevents the read

### Requirement: `model-access/FR-006` — reads that run unauthorized, and why that is safe

`credential_funding_source/2` and `credential_problem/2` SHALL read with `authorize?: false`.

The tenant being asked about is the tenant the call is already being made for, so there is
no scope to borrow — the resolution happens on the control plane before any actor context
exists, the same position as `Lagrange.Metering`'s writes. Neither function returns anything
from which a credential could be reconstructed (`015-FR-005`).

#### Scenario: the unauthorized reads leak nothing {#model-access/FR-006/S1}

- **WHEN** `credential_funding_source/2` or `credential_problem/2` runs with
  `authorize?: false`
- **THEN** the returned value carries no credential value and no credential id
- **AND** the tenant asked about is the tenant the call was made for
