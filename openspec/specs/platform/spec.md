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
