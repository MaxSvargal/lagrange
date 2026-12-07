## MODIFIED Requirements

### Requirement: `deployment/FR-263` - every seat clone of a repository shares one recorded-pass store

For the repository marked `prepush: true`, the `loop_host` play SHALL create `<lagrange_loop_mirror_root>/<repo>.passes` as a directory owned by `lagrange_loop_mirror_owner`, group `lagrange_loop_group`, mode 2775, write its path to `PREPUSH_PASSES` in each prepush account's settings, and change nothing on a second converge. Before it starts a run, `lagrange-prepush`, and `lagrange-lane-gate` with `LANE_GATE_PASSES`, SHALL make the six stores of the chosen seat clone's git directory, named as `Gatehouse.Tests.Store` names them from the basename of the clone's `tests: [store:]` (`gatehouse-test-passes` when it has none, `~/.x-passes` and `/a/.x-passes` both giving `.x-passes`): that basename, and that basename minus `-passes` followed by `-skipped`, `-failed`, `-durations`, `-steady` and `-steps`, symlinks to the plain entries of the shared directory (`passes`, `skipped`, ...), creating them; the shared directory's entries under the clone's names SHALL become symlinks to the plain ones as well. The converge SHALL do the same for each account's loop checkout. A real directory found in any of these places SHALL be merged into the plain entry, keeping files the plain entry holds, and replaced by the link. The helper and the unit it starts SHALL run with umask 002.

#### Scenario: the converge makes the shared directory {#deployment/FR-263/S1}
- **GIVEN** a prepush repository and an account with two seats and a loop checkout
- **WHEN** the loop host converges, twice
- **THEN** `<repo>.passes` exists with mode 2775 and `PREPUSH_PASSES` names it, the loop checkout's store links to its plain `passes`; the second converge changes nothing

#### Scenario: two seats keep one store {#deployment/FR-263/S2}
- **GIVEN** a converged host and runs started in seats 1 and 2
- **WHEN** a pass is recorded through seat 1's store
- **THEN** both seats' stores are symlinks to the shared directory and seat 2 sees the pass

#### Scenario: an existing store is merged {#deployment/FR-263/S3}
- **GIVEN** a seat clone with a real pass directory and a shared directory holding other passes
- **WHEN** a run starts in that seat
- **THEN** the shared directory holds both sets, the seat's store is a symlink, and a second run changes nothing

#### Scenario: the stores take the setting's names {#deployment/FR-263/S4}
- **GIVEN** a clone whose `.gatehouse.exs` sets `store: "lagrange-test-passes"` and holds a real `lagrange-test-passes`, or sets `store: "~/.x-passes"` or an absolute path ending in `.x-passes`
- **WHEN** the helper links it
- **THEN** its six stores and the shared directory's six entries under those names link to the plain entries, the pass is in `passes`, and a second run prints nothing; a link that cannot be made fails with `ln`'s reason

#### Scenario: the variable's store is merged into the plain one {#deployment/FR-263/S5}
- **GIVEN** a shared directory whose `gatehouse-test-passes` is a real directory beside a plain `passes`
- **WHEN** the helper links a clone
- **THEN** `gatehouse-test-passes` links to `passes`, which holds both sets keeping its own file where both hold one
