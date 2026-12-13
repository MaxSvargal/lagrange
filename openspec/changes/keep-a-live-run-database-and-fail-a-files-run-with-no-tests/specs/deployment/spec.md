## ADDED Requirements

### Requirement: `deployment/FR-9182` - a files gate with no test summary or no test run fails

A files gate (`deployment/FR-1623`) whose runs all exit 0 SHALL exit 1, and
its summary line SHALL say `exit 1`, when a directory's run printed no test
summary or when the runs' tests less their excluded ones are 0.

#### Scenario: a run cut off with no summary fails {#deployment/FR-9182/S1}
- **GIVEN** a stub `mix test` that prints a `FATAL 3D000` line and no summary, and exits 0
- **WHEN** the files gate runs its file
- **THEN** it prints `files: . printed no test summary` and `files: 0 tests, 0 failures in 1 directories, exit 1`, and exits 1

#### Scenario: no test run fails {#deployment/FR-9182/S2}
- **GIVEN** a stub `mix test` that prints `0 tests, 0 failures`, and one that prints `2 tests, 0 failures, 2 excluded`, each exiting 0
- **WHEN** the files gate runs each alone
- **THEN** each exits 1, and a run of it beside a file whose tests ran exits 0
