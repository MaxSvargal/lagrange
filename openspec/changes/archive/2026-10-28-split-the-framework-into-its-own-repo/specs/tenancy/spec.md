## MODIFIED Requirements

### Requirement: `tenancy/FR-016` — every row of an organization's content carries the organization, and the removal finds its own order

Each resource whose rows are an organization's content SHALL declare it on
the resource: the column that holds the organization, and either that the
removal deletes the rows or the reason they are kept. The column SHALL be an
attribute of the resource itself, not reached through a relationship, and
SHALL NOT be null.

A row whose organization follows from a parent row SHALL take it from that
parent when the row is created. The organization SHALL NOT be taken from the
caller's input for such a row.

The removal of `tenancy/FR-015` SHALL find its steps from these
declarations among the resources of the configured domains, and SHALL
delete a child before any parent whose foreign key the child's rows would
block. It SHALL name no resource of another context. A resource with a
column named `tenant_id`, `owner_ref` or `tenant_ref` and no declaration
SHALL fail the build.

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

### Requirement: `tenancy/FR-020` — a fair fetch reads at most its demand per tenant

A queue fetch (`Lagrange.Tenancy.FairEngine`) SHALL keep its order, every
tenant's first job, then every second, each tenant's own by priority, then
schedule, then id, while ranking at most as many of one tenant's available
jobs as the fetch asks for, so its cost follows the number of tenants
waiting rather than the backlog.

#### Scenario: a deep backlog does not hold another tenant back {#tenancy/FR-020/S1}
- **WHEN** one tenant has 50 available jobs in a queue, another has 1, and a fetch asks for 2
- **THEN** it takes one job of each

#### Scenario: within a tenant, priority still orders the jobs {#tenancy/FR-020/S2}
- **WHEN** one tenant has jobs of priority 3 and 0 and a fetch asks for 1
- **THEN** it takes the priority 0 job
