## ADDED Requirements

### Requirement: `testing/FR-1731` - a package build rebuilds a dependency that lost a beam

Before it compiles a directory that has its own build, the gate SHALL make Mix rebuild each Hex package of that build whose
`ebin` lacks a module its `.app` names, and each package that reads it, as for a moved dependency (`testing/FR-1547`). A
package whose `ebin` holds every module of its `.app`, or that has no readable `.app`, SHALL keep its stamp.

#### Scenario: a torn build is rebuilt with its readers {#testing/FR-1731/S1}
- **GIVEN** a package build whose versions are the lock's and whose stamps follow the dependency order, where `spark`'s `.app` names a module with no beam, `ash` reads `spark`, and `jason`'s `ebin` holds every module of its `.app`
- **WHEN** the directory compiles
- **THEN** the scm stamps of `spark` and `ash` were removed before the compile, and `jason` kept its stamp
