## ADDED Requirements

### Requirement: `verification/FR-1584` - the ceiling halt report ranks processes by the binary they reference

When the watchdog of `verification/FR-1179` halts a VM, its report SHALL also name the five processes that reference
the most refc binary bytes, as the sum of the sizes `Process.info(pid, :binary)` lists, each with its pid, megabytes and
label as the largest processes are named, and the share of the VM's binary memory those five reference, in a line
starting `held binary:`.

#### Scenario: a binary holder is named {#verification/FR-1584/S1}
- **GIVEN** a VM whose watchdog ceiling is its current total plus 200 MB, and a process labelled `:holder` with a 1 MB heap that receives 300 MB of refc binaries and keeps them
- **WHEN** the VM passes its ceiling
- **THEN** it halts with status 137 and stderr has a `held binary:` line whose first entry is `:holder` with at least 300 MB, and the share of binary memory it names is at least 90%

### Requirement: `verification/FR-1585` - a VM ceiling halt is a red of the tree, not a host fault

A test lane that exits with status 137 and whose log holds the ceiling line of `verification/FR-1179` SHALL be reported
`LANE FAILED (vm ceiling C MB, binary B MB), full log at LOG`, with C the ceiling and B the binary memory that line
names. A lane that exits 137 without the line SHALL keep the `LANE FAILED (137)` report. The landing queue SHALL count a
`FAILED (vm ceiling` line as a red of the tree and SHALL NOT requeue the run as a host fault for it.

#### Scenario: a ceiling halt is named in the lane line {#verification/FR-1585/S1}
- **GIVEN** a fixture lane whose VM prints the ceiling line with a ceiling of 8192 MB and binary 12698 MB and exits 137
- **WHEN** the lanes report it
- **THEN** the line is `LANE FAILED (vm ceiling 8192 MB, binary 12698 MB), full log at LOG` and no line holds `FAILED (137)`

#### Scenario: another kill keeps 137 {#verification/FR-1585/S2}
- **GIVEN** a fixture lane killed by SIGKILL from outside, with no ceiling line
- **WHEN** the lanes report it
- **THEN** the line is `LANE FAILED (137), full log at LOG`
