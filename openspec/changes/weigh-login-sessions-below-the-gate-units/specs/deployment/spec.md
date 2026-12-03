## ADDED Requirements

### Requirement: `deployment/FR-1941` - login sessions weigh less than the loop owner's gate units

The `loop_host` role SHALL read the accounts of `lagrange_loop_session_passwd` (default `/etc/passwd`) and write,
under `lagrange_loop_session_units` (default `/etc/systemd/system`), for each account whose uid is from 1000 to 59999
other than the loop owner, `user-<uid>.slice.d/50-lagrange-session.conf` with `CPUWeight` from
`lagrange_loop_session_cpu_weight` (default 25), `CPUQuota` of `lagrange_loop_session_cpus` (default 4) times 100% and
`MemoryHigh` from `lagrange_loop_session_memory_high` (default `25%`), and `user@<owner uid>.service.d/50-lagrange-cpu.conf`
with `CPUWeight` from `lagrange_loop_manager_cpu_weight` (default 1000). It SHALL write no session drop-in for a system
account, for the owner or for the template `user-.slice`, and SHALL remove a session drop-in it wrote for a uid that is
no longer such an account. When a file changes it SHALL run `systemctl daemon-reload`, and a second converge SHALL
change nothing. A value out of range SHALL fail the play before any file is written, naming the variable. An empty
`lagrange_loop_session_cpu_weight` SHALL remove every file it wrote.

#### Scenario: the defaults weigh sessions below the gates and settle {#deployment/FR-1941/S1}
- **GIVEN** a converge that sets none of the four variables, an owner of uid U and a passwd file with U, a person of uid 1002 and a system account of uid 996
- **WHEN** the play runs twice
- **THEN** `user-1002.slice.d/50-lagrange-session.conf` holds `CPUWeight=25`, `CPUQuota=400%` and `MemoryHigh=25%`, no session drop-in exists for U, for 996 or under `user-.slice.d`, `user@U.service.d/50-lagrange-cpu.conf` holds `CPUWeight=1000`, the first run reloads systemd and the second reports `changed=0`

#### Scenario: a bad bound fails the play {#deployment/FR-1941/S2}
- **GIVEN** a converge with `lagrange_loop_session_cpus: 0` or `lagrange_loop_manager_cpu_weight: 20000`
- **WHEN** the play runs
- **THEN** it fails naming the variable, and no file is written

#### Scenario: turned off, the files go {#deployment/FR-1941/S3}
- **GIVEN** a host converged with the defaults
- **WHEN** a converge sets `lagrange_loop_session_cpu_weight: ""`
- **THEN** the person's session drop-in and the manager's drop-in are removed and systemd is reloaded

#### Scenario: an account gone from the passwd file loses its drop-in {#deployment/FR-1941/S4}
- **GIVEN** a host converged with the defaults and a person of uid 1002
- **WHEN** the person is removed from the passwd file and the play runs
- **THEN** `user-1002.slice.d/50-lagrange-session.conf` is removed and systemd is reloaded
