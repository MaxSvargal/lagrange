## ADDED Requirements

### Requirement: `testing/FR-1750` - a queued detach is a detached run

When a detached remote gate's host answers exit 0 with
`lane-gate: run ID of REPO queued N`, `Gatehouse.HeavyRun.Remote.start/4`
SHALL return `{:detached, ID}`, and `mix gatehouse.remote GATE --detach` SHALL
print ID with its queue position N and the attach command, and SHALL exit 0.
Any other exit-0 answer without a run id SHALL stay a refusal.

#### Scenario: a queued run is reported as detached {#testing/FR-1750/S1}
- **GIVEN** a seat whose host prints `lane-gate: run R1 of lagrange queued 2` and exits 0
- **WHEN** `mix gatehouse.remote precommit --seat check --detach` runs
- **THEN** it prints R1, the position 2 and `mix gatehouse.remote attach R1 --seat check`, and exits 0

#### Scenario: an exit 0 without an id stays refused {#testing/FR-1750/S2}
- **GIVEN** a seat whose host prints nothing and exits 0
- **WHEN** the same command runs
- **THEN** it prints `refused the run (exit 0)` and exits 1
