## ADDED Requirements

### Requirement: `testing/FR-9162` - a focused run spills to the next check host

`lagrange-lane-run REPO GATE` SHALL read its check hosts, in order, from
`LANE_RUN_HOST`, the first the primary, and SHALL send each run to the
primary first. When the primary answers 75 before a seat took the run, or
does not answer (ssh's 255), the run SHALL go to each next host in order
with `--fallback`, which that host refuses with 75 while its CPU is at its
ceiling (`coding-loop/FR-1919`). The first host whose seat takes the run
SHALL stream its output here and its exit SHALL be this one's, a 75 after
a seat took the run included. When no host takes it, every host SHALL be
asked again, the primary first, every `LANE_RUN_POLL_S` until the wait
ends; then it SHALL exit with the primary's code of the last round. A
next host that answers any other exit before a seat took the run (a
lane-gate that does not know `--fallback` answers 2 with its usage line)
SHALL end the run at once with that exit and one line naming the host and
telling to converge it or drop it from the check hosts, and SHALL NOT be
asked again. A
lane-gate entry that admits a fallback claim SHALL run it under a
`CPUQuota` of `(LANE_GATE_FALLBACK_CPU_MAX_PCT - B) x nproc` percent, B the
host's CPU busy percent read at its start, at least 100. The loop role
SHALL write every check host of `lagrange_check_hosts` into
`LANE_RUN_HOST` and `lagrange_loop_fallback_cpu_max_pct` (85) into the
lane-gate settings.

#### Scenario: a busy primary spills the run {#testing/FR-9162/S1}
- **GIVEN** check hosts `seat other`, a primary that answers 75 and a second host whose seat ends the run with exit 3
- **WHEN** `lagrange-lane-run p GATE` runs
- **THEN** the second host is asked with `--fallback`, its output streams here, the run exits 3, a line names the spill, and no `mix` stub ran here

#### Scenario: a free primary is filled first {#testing/FR-9162/S2}
- **GIVEN** the hosts of S1 and a primary that takes the run
- **WHEN** it runs
- **THEN** the second host is never asked

#### Scenario: every host busy waits with the primary first {#testing/FR-9162/S3}
- **GIVEN** the hosts of S1, both busy for two rounds
- **WHEN** it runs with `--wait 1`
- **THEN** the hosts are asked `seat other seat other` and it exits 75 saying nothing ran here

#### Scenario: an admitted fallback run is held under the host bound {#testing/FR-9162/S4}
- **GIVEN** a check host at 79% CPU busy with `LANE_GATE_FALLBACK_CPU_MAX_PCT=85` and a run another host sends with `--fallback`
- **WHEN** the entry starts the run's unit
- **THEN** the unit gets `CPUQuota` of 6 x nproc percent, at least 100, and a run claimed without `--fallback` gets none

#### Scenario: the role writes every check host {#testing/FR-9162/S5}
- **GIVEN** check hosts `gate@178.0.0.1` then `dev1@130.0.0.1`
- **WHEN** the role renders `lane-run.env`
- **THEN** it holds `LANE_RUN_HOST="gate@178.0.0.1 dev1@130.0.0.1"`, and the lane-gate settings carry the bound 85

#### Scenario: a next host whose lane-gate does not know the flags fails closed {#testing/FR-9162/S6}
- **GIVEN** check hosts `seat other`, a primary that answers 75 and a second host that answers 2 with its usage line and takes no seat
- **WHEN** `lagrange-lane-run p GATE --wait 60` runs
- **THEN** it exits 2 after one round, with one line naming `other` and `--fallback`, and no host is asked again
