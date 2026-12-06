## ADDED Requirements

### Requirement: `deployment/FR-2202` - the fleet's loop role brings the steward and its one policy

A host whose fleet row has the role `:loop` SHALL be converged with the steward's account, checkout, units, timer and health pass, and its steward policy SHALL be written from the fleet file's `steward:` key with the estate's platform entries first. A host whose fleet row has no `:loop` role SHALL have the steward's and the health pass's units stopped and removed. A converge of a fleet host whose inventory sets `lagrange_steward_enabled` or `lagrange_steward_policy`, or of a fleet `:loop` host when the fleet file has no `steward:` key, SHALL fail before its first change, naming the variable or the key.

#### Scenario: a loop host takes the steward and the fleet's policy {#deployment/FR-2202/S1}
- **GIVEN** a fleet file with `steward: "[allow: [...]]"`, a row `a` with role `:loop` and a row `b` with role `:check`
- **WHEN** the converge variables of `a` and of `b` are derived
- **THEN** `a`'s variables enable the steward with the fleet's policy text, and `b`'s disable it

#### Scenario: a loop host moved to another row keeps no steward behind {#deployment/FR-2202/S2}
- **GIVEN** a fleet in which `a`'s row lost `:loop` and `c`'s row gained it
- **WHEN** `a` and `c` are converged
- **THEN** `a` has no steward or health unit and timer, and `c` has both, with the same policy text `a` had

#### Scenario: an inventory copy of the policy is refused {#deployment/FR-2202/S3}
- **GIVEN** a fleet host whose inventory sets `lagrange_steward_policy`
- **WHEN** it is converged
- **THEN** the converge fails before its first change, naming `lagrange_steward_policy` and the fleet's `steward:` key
