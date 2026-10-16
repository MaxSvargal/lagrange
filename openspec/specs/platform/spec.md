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
