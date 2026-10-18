# platform Specification

## Purpose
The platform services below the products and the engine: tenancy, accounts,
billing, metering, routing, operators, storage and hosting, and the resource
kernel they and the engine share. A platform unit names nothing above it.

## Requirements

### Requirement: `platform/FR-004` — the resource kernel names no platform context

The `Axonn.Resource` extension and `Axonn.Scope`, with their checks,
changes, transformers and verifiers, SHALL live in the Mix project
`packages/axonn_resource`. That project SHALL depend on `ash` and
`ash_postgres` and on no other runtime library, and SHALL NOT depend on
`apps/axonn`.

No module of the package SHALL name an `Axonn` module the package does not
define. What the kernel needs from the platform SHALL come from the
`:axonn_resource` application environment: the operator check, the step-up
check and the audit change that `OperatorAccess` injects, the repo
`PlatformRepo` sets, and the tenant source `Scope` reads a tenant through.

A scope SHALL be built only for an active tenant, as before; which tenant
is active SHALL be the tenant source's answer.

#### Scenario: the package names nothing outside itself {#platform/FR-004/S1}
- **WHEN** every `Axonn.*` module name in the package's source is collected
- **THEN** each one is defined in the package

#### Scenario: an adopting resource gets the configured bypass and audit {#platform/FR-004/S2}
- **WHEN** a resource that adopts `OperatorAccess` is introspected
- **THEN** its first policies are the platform-admin bypass and the configured operator check
- **AND** its global changes include the configured audit change on create, update and destroy

#### Scenario: an inactive tenant gets no scope {#platform/FR-004/S3}
- **WHEN** `Axonn.Scope.for_tenant/2` is called for a suspended tenant
- **THEN** it returns `{:error, :tenant_suspended}`
- **AND** for an active tenant it returns a scope whose `tenant_id/1` is that tenant's id

### Requirement: `platform/FR-030` — a context's exports are generated where mechanical and listed only where used

A context's exports SHALL be the modules its entry lists plus every Ash
domain the `:axonn` application configures in `ash_domains` that belongs
to the context, and every resource that domain declares. A generated
export SHALL NOT also be listed.

A reference SHALL be a module name written in code of another context. A
module's own definition SHALL NOT be a reference to it, and neither SHALL
configuration nor a worker name carried in job arguments: a stub kept so a
queued job under an old worker name still runs references only the module
it delegates to.

A listed export that no file outside its context names SHALL fail the
check and SHALL be named in the failure.

#### Scenario: a configured domain's resource is reached without being listed {#platform/FR-030/S1}
- **WHEN** a file of one context names a resource of another context's configured domain, and that context lists neither the domain nor the resource
- **THEN** the check reports no violation for it
- **AND** the same context listing that resource is reported as listing a generated export

#### Scenario: a module's definition does not reference it {#platform/FR-030/S2}
- **WHEN** a file of one context defines a module whose name falls in another context and delegates to a third context's module
- **THEN** the defined module is not a reference
- **AND** the delegation target is

#### Scenario: an export nothing outside names fails {#platform/FR-030/S3}
- **WHEN** a context lists an export that no file outside it names
- **THEN** the check reports that export

#### Scenario: the tree has no dead or generated listing {#platform/FR-030/S4}
- **WHEN** the check runs over the umbrella's lib trees
- **THEN** no listed export is unused and none is a generated export

### Requirement: `platform/FR-031` — each context's listed exports have a ceiling that only goes down

Each context SHALL have a ceiling on the number of exports it lists,
committed in `ops/baselines/context_exports.tsv`. The check SHALL fail
when a context lists more exports than its ceiling, and SHALL fail when it
lists fewer until the ceiling is lowered to the new count, naming the
context and both numbers either way. A context without a ceiling SHALL
fail the same way.

#### Scenario: a context above its ceiling fails {#platform/FR-031/S1}
- **WHEN** a context lists one export more than its ceiling
- **THEN** the check reports that context with its count and its ceiling

#### Scenario: a context below its ceiling fails until the ceiling is lowered {#platform/FR-031/S2}
- **WHEN** a context lists fewer exports than its ceiling
- **THEN** the check reports that context and asks for the ceiling to be lowered to its count

#### Scenario: the tree matches its ceilings {#platform/FR-031/S3}
- **WHEN** the committed ceilings are compared with the listed exports
- **THEN** every context has a ceiling equal to its count

### Requirement: `platform/FR-032` — no Ash relationship points to a higher layer

`Ops.ReferenceLayers.reverse(references, layer_of)` SHALL return each
`{source, name, destination}` reference whose destination's layer is
above its source's (`:l1` below `:l2` below `:l3`), where `layer_of`
answers a source's or destination's layer, and SHALL raise naming the
source or destination when `layer_of` answers `nil`.
`Ops.ReferenceLayers.module_layer/1` SHALL answer the layer
`ops/contexts.exs` gives the context named by a module's second segment,
or `nil`. `Ops.ReferenceLayers.relationships(domains)` SHALL return one
reference per relationship of each resource of the domains, and one for
the `through` resource of each `many_to_many`. The `reference_layers`
precommit step SHALL fail when `reverse/2` over the configured domains'
relationships with `module_layer/1` is not empty, naming each reference.

#### Scenario: the configured domains hold no reverse relationship {#platform/FR-032/S1}
- **WHEN** `reverse/2` runs over the relationships of every configured domain with `module_layer/1`
- **THEN** it returns an empty list

#### Scenario: a platform relationship to a product resource is reported {#platform/FR-032/S2}
- **WHEN** `reverse/2` is given `{Axonn.Hosting.Project, :templates, Axonn.Design.Template}` and `{Axonn.Design.Variant, :run, Axonn.Engine.Run}` with `module_layer/1`
- **THEN** it returns the first and not the second

#### Scenario: a module with no layer fails {#platform/FR-032/S3}
- **WHEN** `reverse/2` is given a reference whose destination is `Axonn.Nowhere.Thing`, with `module_layer/1`
- **THEN** it raises, naming `Axonn.Nowhere.Thing`

### Requirement: `platform/FR-033` — no foreign key points to a higher layer

`Ops.ReferenceLayers.table_layer(domains)` SHALL return a function
answering a table's layer: the layer of the resource of the domains whose
table it is, and `:l1` for a table no resource owns.
`Ops.ReferenceLayers.foreign_keys(repo)` SHALL return one
`{table, constraint, referenced_table}` per foreign key in the repo's
`public` schema. `reverse/2` over the foreign keys of the migrated
platform database with `table_layer/1` of the configured domains SHALL
be empty.

#### Scenario: the migrated database holds no reverse foreign key {#platform/FR-033/S1}
- **WHEN** `reverse/2` runs over `foreign_keys/1` of the migrated test database with `table_layer/1` of every configured domain
- **THEN** it returns an empty list, and `foreign_keys/1` returned at least one key

#### Scenario: a table no resource owns counts as the platform's {#platform/FR-033/S2}
- **WHEN** `table_layer/1` of every configured domain is asked for `oban_jobs` and for `design_variants`
- **THEN** it answers `:l1` for the first and `:l3` for the second

### Requirement: `platform/FR-043` — a reference made through a port may point up

`ops/ported_references.exs` SHALL list each reference a resource of a lower
layer makes to a destination its host configures, as `{source,
relationship, {app, config path}}`. `Ops.ReferenceLayers.ported/0` SHALL
return `{source, relationship, destination}` for each entry, with the
module the config path names, and SHALL raise naming an entry whose path
names nothing. `Ops.ReferenceLayers.without_ported(references, ported)`
SHALL return `references` without each relationship in `ported` and each
foreign key between the tables of a ported source and destination. The
`platform/FR-032` and `platform/FR-033` checks SHALL run `reverse/2` over
`without_ported/2` of their references.

#### Scenario: each ported reference is a relationship of a configured domain {#platform/FR-043/S1}
- **WHEN** `ported/0` runs against the test config
- **THEN** each reference it returns is among `relationships/1` of the configured domains

#### Scenario: a ported reference is dropped as a relationship and as its foreign key {#platform/FR-043/S2}
- **WHEN** `without_ported/2` is given `{Axonn.Engine.Thread, :project, Axonn.Hosting.Project}` as ported, that relationship, another of the same source and destination, the foreign key from `engine_threads` to `hosting_projects`, and one from `engine_threads` to `engine_runs`
- **THEN** it returns the other relationship and the `engine_runs` key

### Requirement: `platform/FR-005` — the kernel derives a domain's isolation cases

`Axonn.Resource.Test.Isolation.cases(domain)` SHALL return one case
`{resource, kind}` for each resource of the domain whose policies isolate
on the tenant (`Axonn.Resource.TenantIsolation.classify/1` answers
`{:recognised, _}`) and each of `:read`, `:update`, `:destroy` for which
the resource has a primary action. A resource whose policies do not
concern the tenant SHALL have no case.

#### Scenario: every case is a tenant-scoped resource and an action it has {#platform/FR-005/S1}
- **WHEN** the cases of a configured domain are derived
- **THEN** each case's resource classifies as recognised, its kind is one of read, update or destroy, and the resource has a primary action of that kind

#### Scenario: a resource that does not concern the tenant has no case {#platform/FR-005/S2}
- **WHEN** the cases of every configured domain are derived
- **THEN** no case names a resource that classifies as `:none`

### Requirement: `platform/FR-006` — a case seeds two tenants and proves one cannot reach the other

`Axonn.Resource.Test.Isolation.check(case, tenants, opts)` SHALL seed a
row of the case's resource for each of two tenants and, acting with the
first tenant's scope, read, update or destroy the second tenant's row.
It SHALL answer `:isolated` when the second tenant's row was not
returned, not changed and not removed, and `{:leaked, detail}` otherwise.
`two_tenants/0` SHALL return two distinct active tenants with a scope
each.

#### Scenario: a tenant-scoped resource is isolated {#platform/FR-006/S1}
- **WHEN** the first read case of a configured domain is checked with two tenants
- **THEN** the answer is `:isolated`

#### Scenario: the check sees a leak {#platform/FR-006/S2}
- **WHEN** the same case is checked with `authorize?: false`
- **THEN** the answer is `{:leaked, _}`

### Requirement: `platform/FR-007` — every tenant-scoped resource is covered or excepted

`Axonn.Resource.Test.Isolation.uncovered(domains, except)` SHALL list
each tenant-scoped resource of the domains that has no case and is not
in `except`. An exception SHALL carry a reason; one without SHALL raise.

#### Scenario: an exception needs a reason {#platform/FR-007/S1}
- **WHEN** a resource is excepted with an empty reason
- **THEN** `uncovered/2` raises, naming the resource

#### Scenario: the configured domains leave nothing uncovered {#platform/FR-007/S2}
- **WHEN** `uncovered/2` runs over the configured domains with the platform's exceptions
- **THEN** it returns an empty list

### Requirement: `platform/FR-026` — retention is declared on the resource

A resource whose rows expire SHALL declare a `:prune` destroy action that
removes rows older than its retention age and an AshOban scheduled action
that runs it. The retention age SHALL be read from application config so
an environment can change it. No Oban worker or cron entry outside the
resource SHALL delete that resource's rows. A row younger than the
retention age SHALL never be removed by a prune.

#### Scenario: an expired row is pruned, a young one kept {#platform/FR-026/S1}
- **WHEN** the scheduled prune runs with one effect run older than the retention age and one younger
- **THEN** the older run is gone and the younger remains

#### Scenario: no worker deletes outside the declaration {#platform/FR-026/S2}
- **WHEN** the Oban cron configuration is read
- **THEN** it holds no prune worker for a resource that declares `:prune`
