## ADDED Requirements

### Requirement: `testing/FR-1388` - a gate step records the CPU seconds it used

Each `gate_step` event SHALL hold `cpu_s`, the CPU seconds the step used: the user and system time of every OS process the step started, counted to each process's last reading, plus the BEAM's own CPU time while the step ran, shared among the steps running at the same time in proportion to their reductions. A step whose CPU could not be read SHALL write no `cpu_s`, not 0.

#### Scenario: a step that starts busy children counts their CPU {#testing/FR-1388/S1}
- **GIVEN** a fixture step that starts two OS processes, each doing a fixed amount of work and printing the CPU time it used, and waits for both
- **WHEN** the gate runs it
- **THEN** its `gate_step` event holds a `cpu_s` of at least three quarters of the CPU the processes printed, and they printed at least 4 s

#### Scenario: a step that only waits uses almost none {#testing/FR-1388/S2}
- **GIVEN** a fixture step that sleeps 3 s
- **WHEN** the gate runs it
- **THEN** its `gate_step` event holds a `cpu_s` under 0.5
