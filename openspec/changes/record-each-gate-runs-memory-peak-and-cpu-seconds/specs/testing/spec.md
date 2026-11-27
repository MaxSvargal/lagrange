## ADDED Requirements

### Requirement: `testing/FR-1586` - every lane-gate run records its unit's memory peak, anon at the peak and CPU seconds

Each run of `lagrange-lane-gate REPO GATE` that started a unit SHALL, when it ends by any exit, append to its run log
the line `lane-gate: seat N of REPO GATE exit C: peak P MB, anon A MB at the peak, cpu S s, wall W s` and append one
tab-separated row `end, repo, gate, tree, exit, peak_mb, anon_mb, cpu_s, wall_s` to `runs.tsv` in the lane-gate log
directory. The peak SHALL be the unit's cgroup `memory.peak`, read inside the unit before it ends; the CPU seconds its
cgroup's `cpu.stat` `usage_usec` over one million; the anon the `memory.stat` `anon` of the sample, taken every
`LANE_GATE_POLL_S` while the unit runs, with the highest `memory.current`. A figure that cannot be read SHALL be `-`, and
the run's exit SHALL not change.

#### Scenario: a finished precommit records its cost {#testing/FR-1586/S1}
- **GIVEN** a fixture cgroup tree named by `LAGRANGE_LANE_GATE_CGROUP_ROOT` whose unit group holds `memory.peak` 4823449600, `cpu.stat` `usage_usec 912000000`, and two samples of `memory.current`, 3221225472 with anon 2147483648 and 4613734400 with anon 4188012544
- **WHEN** a `precommit` run of tree T ends with exit 0 after 300 s
- **THEN** its log ends with `lane-gate: seat 1 of demo precommit exit 0: peak 4600 MB, anon 3994 MB at the peak, cpu 912 s, wall 300 s` and `runs.tsv` has one row with those figures and T

#### Scenario: a run stopped at its wall still records {#testing/FR-1586/S2}
- **GIVEN** the fixture of S1 and a wall time the run passes
- **WHEN** the entry stops the run with 124
- **THEN** the row has exit 124 and the figures read

#### Scenario: an unreadable group records dashes {#testing/FR-1586/S3}
- **GIVEN** no readable cgroup files
- **WHEN** a run ends with exit 1
- **THEN** the row holds `-` for peak, anon and cpu, the wall time, and the entry exits 1

### Requirement: `testing/FR-1587` - the heavy status prints each running unit's memory and CPU

`mix gatehouse.heavy status` SHALL add to each running holder's line `mem CUR/PEAK MB, anon A MB, cpu S s`, read from
the holder's unit cgroup (`memory.current`, `memory.peak`, `memory.stat` `anon`, `cpu.stat` `usage_usec`). A holder
whose unit or files cannot be read SHALL print its line as before.

#### Scenario: a running holder shows its figures {#testing/FR-1587/S1}
- **GIVEN** a fixture queue with one running ticket whose unit's fixture cgroup holds `memory.current` 2 GB, `memory.peak` 3 GB, anon 1.5 GB and `usage_usec 120000000`
- **WHEN** `mix gatehouse.heavy status` runs
- **THEN** the holder line ends with `mem 2048/3072 MB, anon 1536 MB, cpu 120 s`

#### Scenario: a holder without a readable unit {#testing/FR-1587/S2}
- **GIVEN** a running ticket whose unit is gone
- **WHEN** `mix gatehouse.heavy status` runs
- **THEN** its line is the base line, with no figures, and the command exits 0
