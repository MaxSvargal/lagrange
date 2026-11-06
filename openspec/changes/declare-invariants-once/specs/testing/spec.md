## ADDED Requirements

### Requirement: `testing/FR-1050` — every declared invariant gets a derived property test

For each invariant a resource declares, a suite that uses the invariants
kit on that resource SHALL derive a property test over generated sequences
of the invariant's `after` actions. It SHALL assert that the keyed check
of `platform/FR-127` refuses or reports exactly when a full scan of `on`
finds a broken row the sequence's last action touched; that a refused step
left no row written; and that a reporting step never returned an error.
Removing the after-action change SHALL make the derived test fail.

#### Scenario: the keyed check agrees with the full scan {#testing/FR-1050/S1}
- **GIVEN** a resource with one refusing invariant and a suite using the invariants kit on it
- **WHEN** the suite runs
- **THEN** a derived property test runs generated action sequences and passes, and deleting the invariant's after-action change makes it fail naming the invariant
