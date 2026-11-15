## MODIFIED Requirements

### Requirement: `platform/FR-004` — the resource kernel names no platform context

The `Lagrange.Resource` extension and `Lagrange.Scope`, with their checks,
changes, transformers and verifiers, SHALL live in the Mix project
`packages/lagrange_resource`. That project SHALL depend on `ash` and
`ash_postgres` and on no other runtime library, and SHALL NOT depend on
`apps/axonn`.

No module of the package SHALL name an `Axonn` module the package does not
define. What the kernel needs from the platform SHALL come from the
`:lagrange_resource` application environment: the operator check, the step-up
check and the audit change that `OperatorAccess` injects, the repo
`PlatformRepo` sets, and the tenant source `Scope` reads a tenant through.

A scope that can write SHALL be built only for an active tenant, as before;
a read-only scope SHALL follow `platform/FR-246`. Which tenant is active SHALL be the tenant source's answer.

#### Scenario: the package names nothing outside itself {#platform/FR-004/S1}
- **WHEN** every `Axonn.*` module name in the package's source is collected
- **THEN** each one is defined in the package

#### Scenario: an adopting resource gets the configured bypass and audit {#platform/FR-004/S2}
- **WHEN** a resource that adopts `OperatorAccess` is introspected
- **THEN** its first policies are the platform-admin bypass and the configured operator check
- **AND** its global changes include the configured audit change on create, update and destroy

#### Scenario: an inactive tenant gets no scope {#platform/FR-004/S3}
- **WHEN** `Lagrange.Scope.for_tenant/2` is called for a suspended tenant without `access: :read`
- **THEN** it returns `{:error, :tenant_suspended}`
- **AND** for an active tenant it returns a scope whose `tenant_id/1` is that tenant's id


## ADDED Requirements

### Requirement: `platform/FR-246` - a suspended tenant gets a read-only scope on request

`Lagrange.Scope.for_tenant/2`, and the constructors that call it, SHALL
take an `access:` option, `:write` by default. With `access: :read` they
SHALL return `{:ok, scope}` for an active or a suspended tenant, and the
scope SHALL say it is read-only. A provisioning or offboarding tenant
SHALL get the same error as without the option.

A create, update or destroy action run under a read-only scope SHALL be
refused before it touches a row, with an error that names the tenant and
its state, so a product can tell its person why. A read action under it
SHALL return the tenant's rows as under a write scope.

#### Scenario: a suspended tenant reads through a read-only scope {#platform/FR-246/S1}
- **GIVEN** a tenant with one row of a tenant-scoped resource, then suspended
- **WHEN** `Lagrange.Scope.for_tenant(tenant_id, access: :read)` is called and the resource is read with that scope
- **THEN** the call returns `{:ok, scope}` whose `tenant_id/1` is the tenant's id
- **AND** the read returns that row

#### Scenario: a write under a read-only scope is refused {#platform/FR-246/S2}
- **GIVEN** the read-only scope of S1
- **WHEN** a create and an update of the resource run with that scope
- **THEN** both are refused with an error naming the tenant and `:suspended`
- **AND** the table holds the same rows as before

#### Scenario: the option opens no other state {#platform/FR-246/S3}
- **WHEN** `Lagrange.Scope.for_tenant/2` is called with `access: :read` for an offboarding tenant, and without it for a suspended tenant
- **THEN** the first returns `{:error, :tenant_offboarding}` and the second `{:error, :tenant_suspended}`
