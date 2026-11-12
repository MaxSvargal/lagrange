## ADDED Requirements

### Requirement: `deployment/FR-347` - converge mirrors a named source at its pinned revision

For each loop repository row with `source` and `ref`, the `loop_host` role
SHALL fetch `source` into the row's bare mirror and set the mirror's branch
to the revision `ref` names. A row without `source` SHALL be handled as
before, and the role SHALL NOT store a credential.

#### Scenario: an empty mirror is filled {#deployment/FR-347/S1}
- **GIVEN** a row `axonn` with `source` and `ref: main` and an empty mirror
- **WHEN** the role converges
- **THEN** the mirror holds the branch at the revision `ref` names and the prepush clone can be made from it

#### Scenario: a row without a source {#deployment/FR-347/S2}
- **GIVEN** a row with no `source`
- **WHEN** the role converges
- **THEN** the mirror's refs are untouched

### Requirement: `deployment/FR-348` - the mirror converge is idempotent

A second converge with the same pin SHALL report no change. A moved pin SHALL
report one change naming the old and new revision. A failed fetch SHALL
report the failure and leave the mirror's refs as they were.

#### Scenario: nothing to do {#deployment/FR-348/S1}
- **GIVEN** a mirror already at the pinned revision
- **WHEN** the role converges again
- **THEN** the mirror task reports `ok` and no ref moves

#### Scenario: the fetch fails {#deployment/FR-348/S2}
- **GIVEN** an unreachable source and a mirror at an older revision
- **WHEN** the role converges
- **THEN** the task reports the failure and the mirror's branch is unchanged
