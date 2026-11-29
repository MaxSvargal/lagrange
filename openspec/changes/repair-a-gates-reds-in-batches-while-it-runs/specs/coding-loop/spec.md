## ADDED Requirements

### Requirement: `coding-loop/FR-1552` - the runner follows a gate's reds while it runs

While a task's gate runs, the runner SHALL read the gate's `lane_red`
events and key each by file, SHALL drop a test on the product's known
failures ledger, and SHALL NOT send the same file twice in one gate.

#### Scenario: reds are read before the gate ends {#coding-loop/FR-1552/S1}
- **WHEN** a scripted gate appends two `lane_red` events for files `a_test.exs` and `b_test.exs` and is still running
- **THEN** the runner holds both files as pending reds before the gate's verdict arrives

### Requirement: `coding-loop/FR-1553` - a gate's reds reach the coder in batches

The runner SHALL close a batch at the configured file count (default 3)
or wait (default 90 s) after its first red, whichever comes first, and
SHALL resume the coder's session once per batch with every red in it,
each marked to be rerun alone first. A red arriving during a coder's
turn SHALL join the next batch. The runner SHALL send at most the
configured number of early batches per gate (default 2) and SHALL count
each as a repair round.

#### Scenario: three reds make one resume {#coding-loop/FR-1553/S1}
- **WHEN** a scripted gate appends reds for three files within 10 s on a seat route
- **THEN** the coder is resumed exactly once, with all three files and the line "rerun it alone first"

#### Scenario: a red during a turn waits {#coding-loop/FR-1553/S2}
- **WHEN** a red arrives while the coder's early-repair turn is running
- **THEN** the turn is not interrupted and the red is sent in the next batch

#### Scenario: the batch cap holds {#coding-loop/FR-1553/S3}
- **WHEN** a gate yields reds for nine files spread over five minutes
- **THEN** at most two early batches are sent and the rest are in the gate's final findings

### Requirement: `coding-loop/FR-1554` - an early repair edits only a tree the gate does not read

When the gate runs on a seat or a private copy, the runner SHALL start
a batch at once. When the gate runs in the task's worktree, the runner
SHALL hold every batch until the gate ends and SHALL send the findings
as one prompt.

#### Scenario: a gate here holds its batches {#coding-loop/FR-1554/S1}
- **WHEN** a gate routed here appends three reds before it ends
- **THEN** the coder is not resumed until the gate's verdict arrives, then once with every finding

### Requirement: `coding-loop/FR-1555` - the final findings drop what an early repair proved

When the gate ends, the runner SHALL drop from its findings each file
an early repair changed and proved green with its scoped check, and
SHALL run the next full gate on the repaired tree when no finding is
left.

#### Scenario: a proven file leaves the findings {#coding-loop/FR-1555/S1}
- **WHEN** an early repair fixes `a_test.exs` and its scoped check is green, and the gate ends red on `a_test.exs` and `c_test.exs`
- **THEN** the next repair prompt names only `c_test.exs`
