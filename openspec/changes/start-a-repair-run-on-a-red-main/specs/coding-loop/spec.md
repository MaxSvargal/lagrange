## ADDED Requirements

### Requirement: `coding-loop/FR-918` - staging records its verdicts in the host stream

`Staging` SHALL append one row to the host verdict stream (`deployment/FR-359`)
for each `prepush` verdict it records for a head of `main`, with `gate`
`prepush`, the commit, the tree, the status and, for a failed verdict, each
failed step with its first finding. The row SHALL be appended in the same pass
that records the verdict, and a pass that finds the row already in the stream
SHALL append nothing.

#### Scenario: a failed verdict reaches the stream {#coding-loop/FR-918/S1}
- **GIVEN** a head H of `main` with no recorded `prepush` verdict, graded red on the step `browser`
- **WHEN** `Staging` records the verdict
- **THEN** the stream holds one `prepush` row of H, status `failed`, naming `browser` and its first finding

#### Scenario: a second pass appends nothing {#coding-loop/FR-918/S2}
- **GIVEN** the stream holds the row of S1
- **WHEN** `Staging` passes over H again and waits on its red verdict
- **THEN** the stream still holds one row of H

### Requirement: `coding-loop/FR-919` - a failed main head is regraded once, then repaired

The steward SHALL support the action `repair`, allowed by a policy entry for a
repository on the trigger `gate: prepush, status: failed`, and SHALL apply it to a
row of the head of that repository's `main` only. The action SHALL first grade the
failed steps of the head's tree once more; when they pass it SHALL record `ok` as
the tree's verdict and one flake row (`testing/FR-1083`) with the steps and the
first run's id, and open no run. When a step fails again it SHALL open one repair
run on a branch `repair/<short head>` off that head, declared `--fixes <head>`,
whose task names the failing files and forbids changing an assertion or a timeout,
and SHALL record the run's start and result as audit rows.

#### Scenario: a flake is cleared by the regrade {#coding-loop/FR-919/S1}
- **GIVEN** a failed `prepush` row of the head H of `main` whose failed step passes on the regrade
- **WHEN** the steward applies `repair`
- **THEN** the tree's verdict is `ok`, one flake row names the step and the first run, and no repair run exists

#### Scenario: a second failure opens a repair {#coding-loop/FR-919/S2}
- **GIVEN** the row of S1 whose failed step fails again on the regrade
- **WHEN** the steward applies `repair`
- **THEN** one run exists on `repair/<short H>` off H, declared `--fixes H`, and its task names the failing file

#### Scenario: a head that is not main is left alone {#coding-loop/FR-919/S3}
- **GIVEN** a failed `prepush` row of a commit that is not the head of `main`
- **WHEN** the steward applies `repair`
- **THEN** it regrades nothing and opens no run

### Requirement: `coding-loop/FR-920` - a repair is one per head and bounded by the policy

At most one repair run SHALL be open for a head. The policy entry's
`limits: [attempts: N]` (default 2) SHALL bound the repair runs per head that ended
red; after the last the steward SHALL escalate one item to the orchestrator naming
the head, the failing files and each attempt, and SHALL open no more for that head.
A new head of `main` SHALL close the repair of the old head. While a repair is open
`Staging`'s wait SHALL name its branch.

#### Scenario: two rows of one head open one repair {#coding-loop/FR-920/S1}
- **GIVEN** two failed rows of the head H, a minute apart, both failing again on the regrade
- **WHEN** the steward applies `repair` to both
- **THEN** one repair run exists for H and the staging wait names `repair/<short H>`

#### Scenario: the attempts are spent {#coding-loop/FR-920/S2}
- **GIVEN** `attempts: 2` and two repair runs of H that ended red
- **WHEN** a third failed row of H arrives
- **THEN** no run starts and one orchestrator item names H, the failing files and both attempts

#### Scenario: a moved head closes the repair {#coding-loop/FR-920/S3}
- **GIVEN** an open repair of H and a landing that moves `main` to H2
- **WHEN** the steward next passes
- **THEN** the repair key of H is closed and a failed row of H2 may open its own
