## ADDED Requirements

### Requirement: `deployment/FR-1626` - a red lane gate run names its red step before its end line

When a lane gate run (`deployment/FR-370`) ends with an exit other than 0 and its log shows a red step, the entry SHALL append one line `lane-gate: red step STEP: LINES` to the run log before its end line, read from the log as `coding-loop/FR-1672` reads a red, with at most three of the step's first lines. The end line SHALL keep its form.

#### Scenario: a red prepush names its red step {#deployment/FR-1626/S1}
- **GIVEN** a run whose gate prints `red: dead_paths failed after 1.0s` and a `dead_paths failed:` block naming `ops/baselines/memory.tsv:10: stale_row`, and exits 1
- **WHEN** the entry's attached client reads the run's output
- **THEN** it reads `lane-gate: red step dead_paths: ops/baselines/memory.tsv:10: stale_row` before the end line, and the entry exits 1

### Requirement: `deployment/FR-1627` - a named commit the mirror does not hold yet is waited for

An entry given `--commit=SHA` (`testing/FR-1524`) whose mirror does not hold SHA SHALL fetch the mirror every `LANE_GATE_POLL_S` seconds for at most `LANE_GATE_MIRROR_WAIT_S` (default 120) seconds, saying once that it waits, and run SHA as soon as the mirror holds it; it SHALL refuse with exit 2 only when the wait ends without it.

#### Scenario: a commit pushed during the wait runs {#deployment/FR-1627/S1}
- **GIVEN** an entry started with `--commit=SHA` two seconds before SHA reaches the mirror, with a wait of 60 s
- **WHEN** SHA is pushed to the mirror
- **THEN** the entry prints that it waits, runs SHA's gate and exits 0; a SHA never pushed is refused with exit 2 after the wait
