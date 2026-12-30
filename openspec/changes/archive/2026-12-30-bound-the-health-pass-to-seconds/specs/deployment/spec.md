## ADDED Requirements

### Requirement: `deployment/FR-2637` - a health pass finishes in seconds and the probes that walk a tree or cross the network run beside it

The health pass of `deployment/FR-1616` SHALL run only collector steps that do not walk a tree, cross the network or read the journal: failed, timers, agents, bare, lasterr, builds and fallback. Each step SHALL run under `LAGRANGE_HEALTH_STEP_SECONDS` (default 5). A step past that wall SHALL be its scope's `unread-SCOPE.txt`, naming the step and "timed out after N s". The collector SHALL run under `timeout lagrange_health_collector_wall_s` (default 20). The service's `TimeoutStartSec` SHALL be `lagrange_health_wall` (default `5min`), which bounds `mix lagrange.loop health`. Its `ExecStopPost` SHALL write the pass's `SERVICE_RESULT` to `DIR/.pass-result`.

The `loop_host` role SHALL install `lagrange-health-probe.service` and `lagrange-health-disk.service`, each with a timer that starts it again a set time after its last run ended (`lagrange_health_probe_every`, 1min, and `lagrange_health_disk_every`, 10min). Both SHALL run at Nice=19 and IOSchedulingClass=idle. The probe service SHALL grant the session records (`coding-loop/FR-1955`). It SHALL fetch the steward checkout's `origin/green` (`coding-loop/FR-1915`), and a failed fetch SHALL not stop it. It SHALL then run `lagrange-health-units --probe`, which writes restarts, units, seats, killed, checkload and checkhost in their existing formats. The disk service SHALL run `lagrange-health-units --disk`, which writes seatdisk (`coding-loop/FR-2242`, `coding-loop/FR-2633`) one tree at a time. Each mode SHALL write the Unix time it ended to `DIR/.stamp-probe` or `DIR/.stamp-disk`.

The pass SHALL write `slow-host.txt`, one line `KIND DETAIL` each:

- for a stamp older than `LAGRANGE_HEALTH_PROBE_BOUND` (600) or `LAGRANGE_HEALTH_DISK_BOUND` (10800) seconds;
- `pass ended RESULT` when `DIR/.pass-result` holds a result other than `success`.

A missing stamp SHALL be written with the pass's time. `mix lagrange.loop health` SHALL raise each line as `health:slow:KIND`, an alert item of `coding-loop/FR-1617`, and SHALL not fetch.

#### Scenario: the pass walks no seat {#deployment/FR-2637/S1}
- **GIVEN** an account home with `lane-gate/demo`, a git clone, a `du` on `PATH` that logs each call, and one `--disk` run that wrote its seat line
- **WHEN** the pass runs with `LAGRANGE_SEATDISK_SECONDS=0`
- **THEN** `du` was called once in all, `seatdisk-gate.txt` holds the `--disk` run's line, and the heartbeat is written

#### Scenario: a late stamp and a failed pass are slow lines {#deployment/FR-2637/S2}
- **GIVEN** a units directory with no stamp
- **WHEN** the pass runs, then runs again with `.stamp-probe` 900 s old, `.stamp-disk` 60 s old and `.pass-result` `timeout`, then with `.pass-result` `success` and a probe bound of 3600
- **THEN** `slow-host.txt` is empty, then holds `probe last finished 9NN s ago, over its bound of 600 s` and `pass ended timeout`, then is empty

#### Scenario: a step past its wall is unread {#deployment/FR-2637/S3}
- **GIVEN** a `ps` that sleeps 30 s and `LAGRANGE_HEALTH_STEP_SECONDS=1`
- **WHEN** the pass runs
- **THEN** it ends in under 10 s, `unread-host.txt` names `builds host: timed out after 1 s`, and the heartbeat is written

#### Scenario: the role walls the pass and installs the probe and disk services {#deployment/FR-2637/S4}
- **GIVEN** the role's variables for accounts `dev1` and `dev2`
- **WHEN** `health.yml` converges
- **THEN** the pass runs its collector under `timeout 20` and has `TimeoutStartSec=5min`, the step wall and the `ExecStopPost`, and no `--probe`. The probe service runs `--probe` and the green fetch, at idle I/O. The disk service runs `--disk` with the seat root, at nice 19 and idle I/O. The timers hold `OnUnitInactiveSec=1min` and `10min`

#### Scenario: each slow line is an alert {#deployment/FR-2637/S5}
- **GIVEN** a `slow-host.txt` with a `disk` line and a `pass ended timeout` line
- **WHEN** the health pass reads the units directory
- **THEN** it finds `health:slow:disk`, naming its age and bound and the disk service's journal, and `health:slow:pass`, naming the pass's journal
