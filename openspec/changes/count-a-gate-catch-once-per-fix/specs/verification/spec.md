## MODIFIED Requirements

### Requirement: `verification/FR-079` — a report proposes demotions from eight weeks of catches

A report SHALL read the ledger over the last eight weeks and list, per
step, its catches as `verification/FR-1184` counts them, its flakes, runs, total seconds, and a
proposed home. A step with no catch in the window SHALL be proposed for
demotion one tier (precommit to prepush, prepush to nightly) or deletion
from nightly, unless it declares that it guards isolation or security. A
step with fewer than eight weeks of rows SHALL be proposed to stay. The
report SHALL also give, over the same window, the share of non-merge commits
that touched only specs, docs or ceilings and baselines, and the share that
touched a package's `lib`. A step that `verification/FR-1185` finds worth moving up a tier SHALL be proposed for promotion instead of staying. The report SHALL change no gate list.

#### Scenario: a silent step is proposed for demotion {#verification/FR-079/S1}
- **GIVEN** a ledger in which a precommit step ran 400 times over eight weeks and never failed
- **WHEN** the report runs
- **THEN** it proposes moving that step to prepush, with its runs and seconds, and the gate lists are unchanged

#### Scenario: a silent isolation step stays {#verification/FR-079/S2}
- **GIVEN** a step that declares it guards isolation and never failed in eight weeks
- **WHEN** the report runs
- **THEN** it proposes the step stay, naming the exemption

#### Scenario: the report gives the process share {#verification/FR-079/S3}
- **GIVEN** eight weeks of history with 100 non-merge commits, 26 touching only `openspec/`, `docs/` or ceilings and baselines, and 33 touching `packages/*/lib`
- **WHEN** the report runs
- **THEN** it prints 26% process-only and 33% library

## ADDED Requirements

### Requirement: `verification/FR-1184` - a catch is counted once per fix, and a flake is not a catch

A `gate_step` event SHALL carry the hash of the working tree its step ran on. Within one lane, the report SHALL count each unbroken run of `failed` or `warned` results of one step as one catch when the next result of that step is a pass on a different tree. When that next pass is on the same tree, the run SHALL count as one flake and not as a catch. A run that has no later result in the window SHALL count as open, and SHALL be neither a catch nor a flake. Results with no lane or no tree hash SHALL each count as a catch when `failed` or `warned`, as before. A step whose window holds flakes and no catch SHALL be proposed "fix the flake" rather than for demotion.

#### Scenario: an agent's retries are one catch {#verification/FR-1184/S1}
- **GIVEN** events of one lane in which `doc_links` failed three times on trees A, A and B, then passed on tree C
- **WHEN** the report runs
- **THEN** `doc_links` shows one catch and no flake

#### Scenario: a pass on the same tree is a flake {#verification/FR-1184/S2}
- **GIVEN** events of one lane in which `deps.audit` failed on tree A and then passed on tree A, and no other `deps.audit` failure in the window
- **WHEN** the report runs
- **THEN** `deps.audit` shows no catch and one flake, and its proposal is "fix the flake"

#### Scenario: rows without a lane count as before {#verification/FR-1184/S3}
- **GIVEN** two `failed` ledger rows of one step with no lane and no tree
- **WHEN** the report runs
- **THEN** the step shows two catches

#### Scenario: a step event carries its tree {#verification/FR-1184/S4}
- **WHEN** a gate runs one step in a fixture repository
- **THEN** its `gate_step` event holds the working-tree hash that `Gatehouse.Gates.run_with_ledger/3` records for that run

### Requirement: `verification/FR-1185` - a step that catches late and runs fast is proposed one tier up

The report SHALL propose promoting a step one tier (nightly to prepush, prepush to precommit) when, in the window, it has at least two catches and its median seconds is no more than the median seconds of the slowest step of the target gate. A step with two or more catches that is slower than that SHALL stay, and the report SHALL print the seconds a promotion would add to the target gate. The report SHALL change no gate list.

#### Scenario: a cheap prepush step that catches {#verification/FR-1185/S1}
- **GIVEN** a prepush step with three catches and a median of 2 seconds, and a precommit whose slowest step has a median of 20 seconds
- **WHEN** the report runs
- **THEN** it proposes promoting the step to precommit, and the gate lists are unchanged

#### Scenario: a slow prepush step that catches {#verification/FR-1185/S2}
- **GIVEN** the state of S1 with the step's median at 60 seconds
- **WHEN** the report runs
- **THEN** the step stays and the report prints that promotion would add 40 seconds to precommit
