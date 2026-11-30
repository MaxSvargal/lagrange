## ADDED Requirements

### Requirement: `deployment/FR-1588` - the run and app slice ceilings follow the host's kind

The fleet's derived values SHALL carry the deriving host's own `role`. The `loop_host` role SHALL take
`lagrange_loop_host_kind`, `loop` or `check`, defaulting to that fleet role and, without a fleet, to `loop`, and SHALL
fail the play before any file is written on another value, naming the variable. When the inventory sets no ceiling of
its own, the role SHALL render `lagrange-runs.slice` with `MemoryHigh=40%` and `MemoryMax=45%` and `app.slice` with
`MemoryHigh=50%` and `MemoryMax=60%` on a `loop` host, and `lagrange-runs.slice` with `MemoryHigh=65%` and
`MemoryMax=75%` and `app.slice` with `MemoryHigh=10%` and `MemoryMax=15%` on a `check` host. A ceiling the inventory
sets SHALL be rendered as set.

#### Scenario: a check host gives the runs most of the memory {#deployment/FR-1588/S1}
- **GIVEN** a fleet with `dev` (loop) then `check` (check), and a converge of `check` that sets no ceiling
- **WHEN** the play renders the slices
- **THEN** `lagrange-runs.slice` holds `MemoryHigh=65%` and `MemoryMax=75%` and the `app.slice` drop-in holds `MemoryHigh=10%` and `MemoryMax=15%`

#### Scenario: a loop host keeps today's split {#deployment/FR-1588/S2}
- **GIVEN** the same fleet, or no fleet, and a converge of `dev` that sets no ceiling
- **WHEN** the play renders the slices
- **THEN** `lagrange-runs.slice` holds `MemoryHigh=40%` and `MemoryMax=45%` and `app.slice` `MemoryHigh=50%` and `MemoryMax=60%`

#### Scenario: an inventory ceiling and a bad kind {#deployment/FR-1588/S3}
- **GIVEN** a converge of `check` with `lagrange_loop_runs_memory_high: "55%"`, and another with `lagrange_loop_host_kind: gate`
- **WHEN** the play runs
- **THEN** the first renders `MemoryHigh=55%` and the check value `MemoryMax=75%`; the second fails before any file is written, naming `lagrange_loop_host_kind`
