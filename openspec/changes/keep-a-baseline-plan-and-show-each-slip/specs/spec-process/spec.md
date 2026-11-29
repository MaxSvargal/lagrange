## ADDED Requirements

### Requirement: `spec-process/FR-002` - a change keeps the baseline plan it was approved with until a person moves it

Approving a change SHALL write `baseline:` into its `.openspec.yaml` with
the start and end the current forecast file gives the change, its open
task count and the day, when the forecast places it; otherwise it SHALL
write none and name the reason. `mix gatehouse.openspec.baseline` SHALL
rewrite the baselines of the named changes, or of every approved and
in-progress change with `--all`, from the current forecast, in one commit
with a `Baseline-Reason:` trailer taken from the required `--reason`. It
SHALL refuse when `GATEHOUSE_ACTOR` is `agent` or `runner`, and SHALL write
nothing when no forecast file exists.

#### Scenario: approval records the plan {#spec-process/FR-002/S1}
- **GIVEN** draft change `a` with 6 open tasks and a forecast file placing `a` from 2026-12-01 to 2026-12-09
- **WHEN** a person approves `a` on 2026-11-26
- **THEN** its `.openspec.yaml` reads status approved and baseline start 2026-12-01, end 2026-12-09, tasks 6, at 2026-11-26

#### Scenario: a re-plan names its reason {#spec-process/FR-002/S2}
- **GIVEN** approved changes `a` and `b` with baselines and a newer forecast file
- **WHEN** a person runs `mix gatehouse.openspec.baseline --all --reason "rates of December"`
- **THEN** one commit rewrites both baselines and carries `Baseline-Reason: rates of December`

#### Scenario: an agent cannot move the plan {#spec-process/FR-002/S3}
- **GIVEN** `GATEHOUSE_ACTOR=agent`
- **WHEN** the baseline task runs for `a`
- **THEN** it refuses, names the person act, and `a`'s baseline is unchanged
