## ADDED Requirements

### Requirement: `testing/FR-1538` - the isolation proof skips one action by name

The tenant isolation helper's `skip:` SHALL take a `{resource, action}`
key with a reason as well as a resource. An action so named SHALL be listed
as skipped with that reason, and every other action of its resource SHALL
still be proven.

#### Scenario: one read is skipped, the rest are proven {#testing/FR-1538/S1}
- **GIVEN** a tenant-scoped resource with a primary read, an update, a destroy, and a named read that does not return its own tenant's row
- **WHEN** the helper runs with `skip:` naming the resource and the named read
- **THEN** the named read is listed as skipped with the reason, and the primary read, the update and the destroy are listed as checked
