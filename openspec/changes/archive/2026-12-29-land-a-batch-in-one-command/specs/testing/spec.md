## ADDED Requirements

### Requirement: `testing/FR-1233` - a pass is imported by tree, with no checkout

`mix gatehouse.passed.import GATE COMMIT REMOTE` SHALL record the remote
pass for COMMIT when the remote row's tree equals the tree of COMMIT as git
stores it, whatever the caller's checkout holds, and SHALL refuse, naming
both trees, when they differ. It SHALL refuse a COMMIT the repository does
not hold.

#### Scenario: a dirty checkout on another branch {#testing/FR-1233/S1}
- **GIVEN** a checkout on branch X with uncommitted edits, and a remote pass row for commit C whose tree equals C's tree
- **WHEN** the import runs for C
- **THEN** the pass for C is recorded and the checkout is unchanged

#### Scenario: a tree that differs {#testing/FR-1233/S2}
- **GIVEN** a remote pass row whose tree differs from C's tree
- **WHEN** the import runs for C
- **THEN** it refuses naming both trees and records nothing
