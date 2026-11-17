## MODIFIED Requirements

### Requirement: `deployment/FR-263` - every seat clone of a repository shares one recorded-pass store

For the repository marked `prepush: true`, the `loop_host` play SHALL create `<lagrange_loop_mirror_root>/<repo>.passes` as a directory owned by `lagrange_loop_mirror_owner`, group `lagrange_loop_group`, mode 2775, write its path to `PREPUSH_PASSES` in each prepush account's settings, and change nothing on a second converge. Before it starts a run, `lagrange-prepush` SHALL make `.git/lagrange-test-passes`, `-skipped`, `-failed`, `-durations`, `-steady` and `-steps` of the chosen seat clone symlinks to the same-named entries under `PREPUSH_PASSES`, creating them; a real directory found there SHALL be merged into the shared one, keeping files the shared one holds, and replaced by the link. The helper and the unit it starts SHALL run with umask 002.

#### Scenario: the converge makes the shared directory {#deployment/FR-263/S1}
- **GIVEN** a prepush repository and an account with two seats
- **WHEN** the loop host converges, twice
- **THEN** `<repo>.passes` exists with mode 2775 and `PREPUSH_PASSES` names it; the second converge changes nothing

#### Scenario: two seats keep one store {#deployment/FR-263/S2}
- **GIVEN** a converged host and runs started in seats 1 and 2
- **WHEN** a pass is recorded through seat 1's `.git/lagrange-test-passes`
- **THEN** both seats' stores are symlinks to the shared directory and seat 2 sees the pass

#### Scenario: an existing store is merged {#deployment/FR-263/S3}
- **GIVEN** a seat clone with a real pass directory and a shared directory holding other passes
- **WHEN** a run starts in that seat
- **THEN** the shared directory holds both sets, the seat's store is a symlink, and a second run changes nothing
