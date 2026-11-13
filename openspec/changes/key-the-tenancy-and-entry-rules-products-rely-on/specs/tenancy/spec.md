## ADDED Requirements

### Requirement: `tenancy/FR-035` - declaring tenant content commits a product to the platform's export and removal, unless it offboards the resource itself

A resource that declares `tenant_content` with no `offboarding` option, or
with `offboarding :platform`, SHALL be part of its organization's export
(`tenancy/FR-031`, unless it declares `export false` with a reason) and of
the removal of `tenancy/FR-015`, whether or not it also declares attribute
multitenancy. A resource that declares `offboarding :product` SHALL be in
neither the platform's export nor its removal, and SHALL keep the row policy
its key derives (`platform/FR-078`) and the fill of its organization from
its parent. `offboarding :product` SHALL carry an `offboarding_reason`, and
SHALL NOT be combined with `kept`, `removed_with`, `export` or
`export_reason`; either SHALL fail compilation naming the resource.
Attribute multitenancy alone SHALL NOT make a resource part of the export
or the removal.

#### Scenario: declared content leaves with its organization {#tenancy/FR-035/S1}
- **GIVEN** organizations A and B with rows of a resource that declares `tenant_content` and attribute multitenancy
- **WHEN** A's export is built and then A's content is removed
- **THEN** the export holds A's rows of that resource and none of B's
- **AND** none of A's rows remains and B's rows are unchanged in number

#### Scenario: content the product offboards stays out of the platform's offboarding {#tenancy/FR-035/S2}
- **GIVEN** rows of organization A of a resource that declares `offboarding :product`
- **WHEN** A's export is built and then A's content is removed
- **THEN** the export holds no row of that resource and A's rows of it remain
- **AND** the resource still carries the derived row policy

#### Scenario: offboarding by the product without a reason fails {#tenancy/FR-035/S3}
- **WHEN** a resource declares `offboarding :product` with no `offboarding_reason`
- **THEN** compilation fails naming the resource and `offboarding_reason`

#### Scenario: offboarding by the product beside a platform treatment fails {#tenancy/FR-035/S4}
- **WHEN** a resource declares `offboarding :product` together with `kept`, or together with `export false`
- **THEN** compilation fails naming the resource and both options

### Requirement: `tenancy/FR-036` - a product's suite holds its tenant resources to the declaration

The test kit SHALL give a product one assertion over the resources of its
configured domains. It SHALL fail, naming each resource, when a resource
has an attribute named `tenant_id`, `owner_ref` or `tenant_ref`, or
declares attribute multitenancy, and declares no `tenant_content`. It SHALL
fail when a resource declares `offboarding :product` and no lifecycle
participant of the product implements `purge/1`. It SHALL pass when every
such resource declares `tenant_content` and every product-offboarded
resource has a participant to remove it.

#### Scenario: an undeclared tenant resource fails the product's suite {#tenancy/FR-036/S1}
- **GIVEN** a domain with a resource on attribute multitenancy and no `tenant_content`
- **WHEN** the assertion runs over that domain
- **THEN** it fails, naming the resource and the attribute

#### Scenario: product offboarding with no participant to remove it fails {#tenancy/FR-036/S2}
- **GIVEN** a domain with a resource that declares `offboarding :product`, and no lifecycle participant implementing `purge/1`
- **WHEN** the assertion runs over that domain
- **THEN** it fails, naming the resource

#### Scenario: a fully declared product passes {#tenancy/FR-036/S3}
- **GIVEN** a domain whose tenant resources each declare `tenant_content`, one of them `offboarding :product`, and a participant implementing `purge/1`
- **WHEN** the assertion runs over that domain
- **THEN** it passes

## MODIFIED Requirements

### Requirement: `tenancy/FR-016` — every row of an organization's content carries the organization, and the removal finds its own order

Each resource whose rows are an organization's content SHALL declare it on
the resource: the column that holds the organization, and either that the
removal deletes the rows, the reason they are kept, or that the product
offboards them (`tenancy/FR-035`). The column SHALL be an attribute of the
resource itself, not reached through a relationship, and SHALL NOT be null.

A row whose organization follows from a parent row SHALL take it from that
parent when the row is created. The organization SHALL NOT be taken from the
caller's input for such a row.

The removal of `tenancy/FR-015` SHALL find its steps from these
declarations among the resources of the configured domains, leaving out a
resource the product offboards, and SHALL delete a child before any parent
whose foreign key the child's rows would block. It SHALL name no resource
of another context. A resource with a column named `tenant_id`, `owner_ref`
or `tenant_ref` and no declaration SHALL fail the build; in a product the
build is the product's suite, through `tenancy/FR-036`.

The removal SHALL read each removed resource in bounded batches by an index,
never by a scan of the table per batch: a resource removed by its own
column SHALL have an index leading with that column and its id, and a
resource removed with its parent SHALL have an index leading with the
column that names the parent. A removed resource without one SHALL fail
the build.

#### Scenario: every content row carries its organization itself {#tenancy/FR-016/S1}
- **WHEN** every resource of the configured domains that declares tenant content is read
- **THEN** its declared column is an attribute of that resource and does not allow null
- **AND** no resource of those domains has a `tenant_id`, `owner_ref` or `tenant_ref` attribute without a declaration

#### Scenario: a child row takes its organization from its parent {#tenancy/FR-016/S2}
- **WHEN** a transcript event is recorded for a run of organization A without naming an organization
- **THEN** the event row holds organization A in its own column

#### Scenario: the removal's order comes from the declarations {#tenancy/FR-016/S3}
- **WHEN** the removal's steps are read
- **THEN** they are exactly the declared resources whose rows are deleted
- **AND** every child appears before each parent its foreign key would block
- **AND** the removal's source names no module outside `Lagrange.Tenancy` and `Lagrange.Resource`

#### Scenario: removing one organization leaves another's run children {#tenancy/FR-016/S4}
- **WHEN** organizations A and B each have a run with events, stages and a wall, and A's content is removed
- **THEN** none of A's run children exists
- **AND** B's run children are unchanged in number

#### Scenario: every removal batch is read by an index {#tenancy/FR-016/S5}
- **WHEN** the removal's steps are read with the database's indexes
- **THEN** each step's table has an index whose leading columns are its organization column and its id
- **AND** each resource removed with its parent has an index whose leading column names that parent

### Requirement: `tenancy/FR-033` — every tenant resource declares its export treatment

A resource that declares `tenant_content` SHALL be exported, SHALL declare
`export false` with a reason, or SHALL declare that the product offboards
it with a reason (`tenancy/FR-035`); a skip without a reason SHALL fail
compilation.

#### Scenario: a skip without a reason fails {#tenancy/FR-033/S1}
- **WHEN** a resource declares `export false` with no reason
- **THEN** compilation fails naming the resource
