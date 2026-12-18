## ADDED Requirements

### Requirement: `coding-loop/FR-10234` - a loop parked only on holds frees its change

When every open run of a change's newest code loop waits on a hold that lifts
by itself, with no ask (`coding-loop/FR-779`), and the change has more open
tasks than those runs, the watch SHALL end that loop, give back its keys and
start the change again by the start rule in a free place. A loop of the change
SHALL skip only the tasks such a run holds and run the others; a newer loop
SHALL not supersede such a run (`coding-loop/FR-1946`), which keeps its hold
until it lifts. Once a newer loop of the change has ended, the change SHALL
wait on the hold. A run that waits on an ask SHALL keep holding its change
(`coding-loop/FR-363`).

#### Scenario: the change's other task starts {#coding-loop/FR-10234/S1}
- **GIVEN** change `c` with tasks 1.1 and 2.1 and a parked loop whose one run holds task 1.1 on `change:x`
- **WHEN** the watch ticks
- **THEN** it starts `c`, the parked loop ends converged and the held run still waits

#### Scenario: a lifted hold starts its task {#coding-loop/FR-10234/S2}
- **GIVEN** the change of S1 after its new loop ended converged
- **WHEN** the watch ticks on a moved base, then the hold lifts and the base moves again
- **THEN** `c` first waits on the hold, then starts

#### Scenario: a held task holds only itself {#coding-loop/FR-10234/S3}
- **GIVEN** change `x` with tasks 2.1 and 2.2 and a run held on a wait with no ask on task 2.1
- **WHEN** a loop of `x` starts
- **THEN** it runs task 2.2, records 2.1 held on that run, and the run still waits
