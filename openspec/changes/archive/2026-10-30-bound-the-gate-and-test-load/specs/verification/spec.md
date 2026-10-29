## ADDED Requirements

### Requirement: `verification/FR-901` — a source scan lists files through git

`Gatehouse.SourceRules.files/2` and `Gatehouse.Registries.Source.files/2`
SHALL list a glob with `**` through `git ls-files` under the glob's literal
prefix, so no walk enters an ignored tree or follows a symlink; outside a git
work tree they SHALL list through `find`, which follows no symlink.

#### Scenario: a looping link does not stall the scan {#verification/FR-901/S1}
- **WHEN** a root holds `packages/x/tmp/loop` linking back to the root and a rule globs `packages/**/*.ex`
- **THEN** both functions return the tracked files in under a second and none under `tmp/`

### Requirement: `verification/FR-902` — the source cache keeps one file per scan

When the source cache saves a scan, it SHALL remove the files of the same
scan name made under another module hash, and drop rows whose file is gone.

#### Scenario: a rule module edit leaves one file per rule {#verification/FR-902/S1}
- **WHEN** a scan is saved under one module hash and then under another
- **THEN** the cache directory holds one file for that scan

### Requirement: `verification/FR-903` — gate and rule code walks no tree from the root

A source rule SHALL fail on a `Path.wildcard` in gate or rule code (the
`gatehouse*` packages and `ops/lib`) whose pattern starts with `**`, called
or piped, unless the `no_root_walk` seam lists the file with its reason;
`Gatehouse.SourceRules.listed/2` and `files/2` are the sanctioned walks.

#### Scenario: a root-wide wildcard is named {#verification/FR-903/S1}
- **WHEN** rule code calls `Path.wildcard(Path.join(root, "**/*.ex"))`
- **THEN** the rule names that file and line

### Requirement: `verification/FR-904` — a runaway rule or step fails by name

Every source rule and gate step SHALL run in a process with a heap cap
(`max_heap_size`, kill). A rule or step killed by it SHALL fail naming
itself and the cap, and the rest of the run SHALL go on.

#### Scenario: a rule over its heap cap is named {#verification/FR-904/S1}
- **WHEN** a rule builds a term past its cap
- **THEN** the source rules report a finding naming the rule and the cap, and the other rules' findings stand

### Requirement: `verification/FR-905` — precommit holds each step's memory to a baseline

The gate summary SHALL show each step's peak memory beside its time. A gate
SHALL fail when a step's peak passes its baseline by more than double plus
100 MB, naming the step, the peak and the baseline.
`mix gatehouse.memory --write` SHALL record the last run's peaks as the
baseline, keeping the rows of steps it did not run.

#### Scenario: a step past its baseline fails {#verification/FR-905/S1}
- **WHEN** a step's baseline is 50 MB and it peaks at 400 MB
- **THEN** the gate fails naming the step, its peak and its baseline

#### Scenario: --write keeps the rows it did not measure {#verification/FR-905/S2}
- **WHEN** the last run measured one step and the baseline holds two
- **THEN** `--write` updates the measured row and keeps the other
