## ADDED Requirements

### Requirement: `testing/FR-1616` - an agents-only host runs no check while a remote seat exists

A host whose loop host profile holds `checks: :gate_host`, or whose environment sets `GATEHOUSE_CHECKS=gate_host` (over the profile; `GATEHOUSE_CHECKS=anywhere` turns it off), SHALL be an agents-only host; the default, `checks: :anywhere`, SHALL keep today's route. On an agents-only host with at least one remote seat, `Gatehouse.HeavyRun.Route.decide/5` SHALL decide a remote seat and never `:local`: the one that finishes first, else the answered one with the most free cores, else the first one named. The heavy queue SHALL take no local seat for a run a remote seat can take, and `mix gatehouse.run precommit` and `mix gatehouse.run prepush` SHALL run on a remote seat. A refused, busy or below-the-floor seat SHALL be asked again every 60 s for up to 120 min, a lost connection retried at most twice, and then the run SHALL fail with a line naming the seat and run nothing here. Only `GATEHOUSE_LOCAL_ONLY=1` or no seat SHALL run a check here.

#### Scenario: the local estimate loses on an agents-only host {#testing/FR-1616/S1}
- **GIVEN** a local seat that finishes a `prepush` in 100 s and a remote seat `check-178` that finishes it in 900 s
- **WHEN** the route decides with `gate_host: true`, without it, with the seat silent, and with no seat
- **THEN** it decides `check-178` with a line ending `(checks: :gate_host, never local)`; without the option it decides local; a silent seat is still decided on an agents-only host; no seat decides local

#### Scenario: a refusing seat is asked again and a lost one fails after two retries {#testing/FR-1616/S2}
- **GIVEN** a seat that refuses twice with `below the floor of 10` and then runs, a seat that loses every run, and a seat that refuses past the bound
- **WHEN** `Gatehouse.HeavyRun.GateHost.call/3` asks each
- **THEN** the first runs after three asks with a `checks: :gate_host, asking again` line, the second fails after three asks with `2 retries spent; checks: :gate_host, the run does not run here`, and the third fails naming `check-178` and the seconds waited

#### Scenario: the knob reads the host profile and the environment over it {#testing/FR-1616/S3}
- **GIVEN** a profile `[name: "dev2", checks: :gate_host]`, then `GATEHOUSE_CHECKS=anywhere` over it, then no profile, then no profile and `GATEHOUSE_CHECKS=gate_host`
- **WHEN** `GateHost.on?/0` reads each
- **THEN** it answers true, false, false and true
