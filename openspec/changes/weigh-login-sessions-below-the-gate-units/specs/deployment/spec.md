## ADDED Requirements

### Requirement: `deployment/FR-1941` - login sessions weigh less than the loop owner's gate units

The `loop_host` role SHALL write, under `lagrange_loop_session_units` (default `/etc/systemd/system`):
`user-.slice.d/50-lagrange-session.conf` with `CPUWeight` from `lagrange_loop_session_cpu_weight` (default 25),
`CPUQuota` of `lagrange_loop_session_cpus` (default 4) times 100% and `MemoryHigh` from
`lagrange_loop_session_memory_high` (default `25%`); `user-<owner uid>.slice.d/50-lagrange-session.conf` that sets
`CPUWeight=100` and empties `CPUQuota` and `MemoryHigh`; and `user@<owner uid>.service.d/50-lagrange-cpu.conf` with
`CPUWeight` from `lagrange_loop_manager_cpu_weight` (default 1000). When a file changes it SHALL run
`systemctl daemon-reload`, and a second converge SHALL change nothing. A value out of range SHALL fail the play before
any file is written, naming the variable. An empty `lagrange_loop_session_cpu_weight` SHALL remove the three files.

#### Scenario: the defaults weigh sessions below the gates and settle {#deployment/FR-1941/S1}
- **GIVEN** a converge that sets none of the four variables and an owner of uid U
- **WHEN** the play runs twice
- **THEN** `user-.slice.d/50-lagrange-session.conf` holds `CPUWeight=25`, `CPUQuota=400%` and `MemoryHigh=25%`, `user-U.slice.d/50-lagrange-session.conf` holds `CPUWeight=100`, `CPUQuota=` and `MemoryHigh=`, `user@U.service.d/50-lagrange-cpu.conf` holds `CPUWeight=1000`, the first run reloads systemd and the second reports `changed=0`

#### Scenario: a bad bound fails the play {#deployment/FR-1941/S2}
- **GIVEN** a converge with `lagrange_loop_session_cpus: 0` or `lagrange_loop_manager_cpu_weight: 20000`
- **WHEN** the play runs
- **THEN** it fails naming the variable, and no file is written

#### Scenario: turned off, the files go {#deployment/FR-1941/S3}
- **GIVEN** a host converged with the defaults
- **WHEN** a converge sets `lagrange_loop_session_cpu_weight: ""`
- **THEN** the three files are removed and systemd is reloaded
