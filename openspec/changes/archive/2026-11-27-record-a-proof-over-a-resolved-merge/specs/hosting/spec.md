## ADDED Requirements

### Requirement: `sandbox/FR-346` — a proof over a resolved merge records its version

When a proof passes while the workspace is in the middle of a merge, and
no conflicted file holds a conflict marker, the platform SHALL conclude
the merge with a commit and record that commit and its tree as the
environment's proven version. When a conflicted file still holds a
marker, the merge SHALL stay in progress and no version SHALL be recorded.

#### Scenario: a resolved merge is concluded and recorded {#sandbox/FR-346/S1}
- **GIVEN** a workspace in a merge whose conflicted file has been resolved
- **WHEN** a proof passes
- **THEN** the merge is concluded by a two-parent commit and the environment's proven commit and tree are that commit's

#### Scenario: a marker left keeps the merge {#sandbox/FR-346/S2}
- **GIVEN** a workspace in a merge whose conflicted file still holds its markers
- **WHEN** a proof passes
- **THEN** the merge is still in progress and the environment has no proven commit
