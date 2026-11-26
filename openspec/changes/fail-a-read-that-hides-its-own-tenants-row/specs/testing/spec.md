## MODIFIED Requirements

### Requirement: `testing/FR-296` — every isolated resource is proven across tenants

The test kit SHALL provide a helper that, for every resource of the given
domains declaring tenant isolation, seeds a row in one tenant and asserts
that no read action run for another tenant returns it and that no update
or destroy for another tenant changes it. A leak SHALL fail naming the
resource and the action. A resource the helper cannot seed SHALL be
reported as skipped, by name.

A resource SHALL count as declaring tenant isolation when it declares Ash
multitenancy, by attribute or by context, as well as when it declares the
tenant isolation section. A caller MAY name the resources to prove
instead of the domains. A run that checks no action SHALL fail, naming
the domains and each skipped resource with its reason (`verification/FR-006`).

A read action that, run for a tenant with that tenant's scope, does not
return the row seeded for that tenant SHALL fail the helper, naming the
resource and the read, unless the caller names the resource in `skip:`
with a reason.

#### Scenario: a leaking read fails {#testing/FR-296/S1}
- **WHEN** a resource's read action loses the tenant filter
- **THEN** the helper fails naming that resource and action

#### Scenario: an isolated domain passes {#testing/FR-296/S2}
- **WHEN** every isolated resource's actions keep the tenant
- **THEN** the helper passes and lists any skipped resource

#### Scenario: attribute multitenancy without the section is proven {#testing/FR-296/S3}
- **GIVEN** a domain whose resources declare `multitenancy strategy: :attribute` and no tenant isolation section
- **WHEN** the helper runs over it, and again after one resource's read action loses the tenant filter
- **THEN** the first run lists each resource's read, update and destroy as checked, and the second fails naming that resource and action

#### Scenario: a proof over nothing fails {#testing/FR-296/S4}
- **GIVEN** a domain with no tenant-scoped resource, and another whose every resource is skipped
- **WHEN** the helper runs over each
- **THEN** both runs fail, the first naming the domain and the second naming each resource with its skip reason

#### Scenario: named resources {#testing/FR-296/S5}
- **GIVEN** a domain with tenant-scoped resources R1 and R2
- **WHEN** the helper runs with `resources: [R1]`
- **THEN** it proves R1's actions and none of R2's

#### Scenario: a read that hides its own tenant's row fails {#testing/FR-296/S6}
- **GIVEN** a tenant-scoped resource whose read policy admits only another tenant's rows
- **WHEN** the helper runs over it, and again with the resource named in `skip:` with a reason
- **THEN** the first run fails naming the resource and its read, and the second lists the resource as skipped with that reason
