## ADDED Requirements

### Requirement: `coding-loop/FR-888` - a fault rehearsal proves each recovery with no hand step

`mix lagrange.loop rehearse --faults` SHALL run the watch and the runner
on a scratch loop host (scratch upstream and clone, a scripted agent, a
sandboxed store) through a change of 4 tasks, and SHALL inject in turn: a
killed coder turn, a diverged base, a load reading over the bound for 20
scripted minutes, an unreachable mirror for 10 scripted minutes, and a
killed watch process. It SHALL pass only when every task converges, no
`act` event by the orchestrator or a person is recorded, no item addressed
to either is open at the end, and each fault's recovery ends inside its
bound; it SHALL write one record per fault naming the fault, its recovery
minutes and its verdict, and exit non-zero naming each fault that did not
recover.

#### Scenario: every fault recovers {#coding-loop/FR-888/S1}
- **GIVEN** a scratch loop host whose recoveries all work
- **WHEN** `rehearse --faults` runs
- **THEN** it exits 0, all 4 tasks converged, and 5 records each hold a verdict `recovered` and minutes within the bound

#### Scenario: a fault that needs a hand step is red {#coding-loop/FR-888/S2}
- **GIVEN** the host of S1 with the killed-coder recovery turned off, so the run waits on an ask
- **WHEN** `rehearse --faults` runs
- **THEN** it exits non-zero, names `coder_kill`, and its record holds `stuck` and the open ask

#### Scenario: a recovery past its bound is red {#coding-loop/FR-888/S3}
- **GIVEN** the host of S1 with a watch restart delayed 20 scripted minutes
- **WHEN** `rehearse --faults` runs
- **THEN** it exits non-zero naming `watch_kill` with 20 minutes over the bound of 15

### Requirement: `coding-loop/FR-889` - the fault rehearsal runs each night and its result is a row

The nightly unit that proves main whole SHALL run `rehearse --faults`
after its own step, and a red result SHALL open one item for the person
naming each fault that did not recover and its record.

#### Scenario: a red night opens one item {#coding-loop/FR-889/S1}
- **GIVEN** a nightly run whose fault rehearsal names `diverged_base`
- **WHEN** the nightly unit ends twice on the same red
- **THEN** one open item for the person names `diverged_base`
