## ADDED Requirements

### Requirement: `platform/FR-249` - an Ash read of a tenant table runs in its tenant's transaction

With the switch of `platform/FR-078` on, an Ash read, aggregate or existence
check of a resource carrying the derived policy, run for a tenant outside a
transaction, SHALL run each of its queries in a transaction whose
`lagrange.tenant` is that tenant, and SHALL return what it returns with the
switch off. Inside an open transaction the read SHALL set its tenant for
that transaction. With the switch off such a read SHALL open no
transaction. A read with no tenant SHALL set none.

#### Scenario: a screen's read sees its tenant's rows {#platform/FR-249/S1}
- **GIVEN** the switch on, and rows of tenant A and tenant B
- **WHEN** a code interface read runs for tenant A outside any transaction
- **THEN** it returns tenant A's rows and none of tenant B's
- **AND** no warning that the read ran outside a transaction is logged

#### Scenario: counts and existence see their tenant's rows {#platform/FR-249/S2}
- **GIVEN** the rows of S1
- **WHEN** `Ash.count`, an `Ash.aggregate` sum and `Ash.exists?` run for tenant A outside a transaction, and a read for tenant A loads an aggregate over a tenant child
- **THEN** each answers over tenant A's rows only, the same as with the switch off

#### Scenario: a search pages through its tenant's rows {#platform/FR-249/S3}
- **GIVEN** the switch on and more matching rows of tenant A than one page holds
- **WHEN** a read for tenant A filters by text, pages by keyset, and is streamed
- **THEN** the pages together hold every matching row of tenant A once and no row of tenant B

#### Scenario: a tenant job reads its tenant's rows {#platform/FR-249/S4}
- **WHEN** a tenant worker job for tenant A reads the resource in its scoped perform, outside a transaction, with the switch on
- **THEN** it reads tenant A's rows

#### Scenario: with the switch off a read opens no transaction {#platform/FR-249/S5}
- **WHEN** the switch is off and the read of S1 runs
- **THEN** the repo issues the read's query and no `BEGIN`

#### Scenario: the tenant ends with the read {#platform/FR-249/S6}
- **WHEN** the read of S1 returns and the same process then reads `current_setting('lagrange.tenant', true)` on a fresh checkout outside a transaction
- **THEN** it reads NULL or an empty string
