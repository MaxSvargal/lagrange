## ADDED Requirements

### Requirement: `testing/FR-296` — every isolated resource is proven across tenants

The test kit SHALL provide a helper that, for every resource of the given
domains declaring tenant isolation, seeds a row in one tenant and asserts
that no read action run for another tenant returns it and that no update
or destroy for another tenant changes it. A leak SHALL fail naming the
resource and the action. A resource the helper cannot seed SHALL be
reported as skipped, by name.

#### Scenario: a leaking read fails {#testing/FR-296/S1}
- **WHEN** a resource's read action loses the tenant filter
- **THEN** the helper fails naming that resource and action

#### Scenario: an isolated domain passes {#testing/FR-296/S2}
- **WHEN** every isolated resource's actions keep the tenant
- **THEN** the helper passes and lists any skipped resource
