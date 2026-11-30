## ADDED Requirements

### Requirement: `testing/FR-1543` - a resource declares a fact's custom reason in its verification section

The `verification` section SHALL accept `custom kind, name, reason`,
naming a fact of the resource that no kit law covers and why. The
resource kit SHALL return each entry from its `custom/1`, so the inventory
lists the fact as `custom` with the reason. Compiling a resource SHALL
fail when an entry names a fact the resource does not have or gives an
empty reason.

#### Scenario: a declared reason covers an identity {#testing/FR-1543/S1}
- **GIVEN** a fixture resource with identity `:by_code` and `custom :identity, :by_code, "checked by the provider's import"`
- **WHEN** `mix lagrange_test_kit.inventory` runs
- **THEN** the identity is listed as `custom` with the reason

#### Scenario: a reason for a fact that does not exist {#testing/FR-1543/S2}
- **WHEN** a resource declares `custom :identity, :by_name` and has no identity `:by_name`
- **THEN** compiling it fails naming `:by_name`
