## ADDED Requirements

### Requirement: `testing/FR-1351` - an agent session's VMs run with busy-wait off

The `SessionStart` hook of the `gatehouse-openspec` plugin SHALL append to
the session's `CLAUDE_ENV_FILE` a line that, each time a shell of the session
sources it, adds `+sbwt none +sbwtdcpu none +sbwtdio none` to `ERL_AFLAGS`
after the words it already holds, unless they already hold a `+sbwt` flag.
The line SHALL add no `+S`, and sourcing it twice in one shell SHALL leave
`ERL_AFLAGS` as sourcing it once does. With no `CLAUDE_ENV_FILE` the hook
SHALL write no such line and go on as before.

#### Scenario: a session with no flags gets busy-wait off {#testing/FR-1351/S1}
- **GIVEN** a fixture checkout, a `CLAUDE_ENV_FILE` and no `ERL_AFLAGS` in the hook's environment
- **WHEN** a session opens in the checkout and a shell sources the env file twice
- **THEN** that shell's `ERL_AFLAGS` is `+sbwt none +sbwtdcpu none +sbwtdio none`, the same three flags the gate's child env adds, and holds no `+S`

#### Scenario: an operator's flags are kept and extended {#testing/FR-1351/S2}
- **GIVEN** the checkout of S1 and a shell whose `ERL_AFLAGS` is `+S 4:4 +A 8`
- **WHEN** the shell sources the env file
- **THEN** its `ERL_AFLAGS` is `+S 4:4 +A 8 +sbwt none +sbwtdcpu none +sbwtdio none`

#### Scenario: an operator's busy-wait choice wins {#testing/FR-1351/S3}
- **GIVEN** the checkout of S1 and a shell whose `ERL_AFLAGS` is `+sbwt short`
- **WHEN** the shell sources the env file
- **THEN** its `ERL_AFLAGS` is `+sbwt short`

### Requirement: `testing/FR-1352` - the heavy-run status counts the VMs left busy-waiting

`mix gatehouse.heavy status` SHALL end its output with one line `vms: <n>
running, <m> without busy-wait off`, where `<n>` counts the `beam.smp`
processes the machine's process list shows and `<m>` those whose command
line carries no `sbwt none` flag, spelled with `+` or `-`. When the process
list cannot be read, the line SHALL be `vms: unknown` followed by the reason,
and the task SHALL exit as it does without the line.

#### Scenario: the VMs are counted {#testing/FR-1352/S1}
- **GIVEN** a process list of three `beam.smp` command lines, one carrying `-sbwt none`, one `+sbwt none` and one no flag, and one `bash` line holding the text `beam.smp`
- **WHEN** `mix gatehouse.heavy status` runs over it
- **THEN** its last line is `vms: 3 running, 1 without busy-wait off`

#### Scenario: an unreadable process list is named, not fatal {#testing/FR-1352/S2}
- **GIVEN** a process list command that exits 1
- **WHEN** `mix gatehouse.heavy status` runs
- **THEN** its last line starts with `vms: unknown` and the task exits 0 as it does with a readable list
