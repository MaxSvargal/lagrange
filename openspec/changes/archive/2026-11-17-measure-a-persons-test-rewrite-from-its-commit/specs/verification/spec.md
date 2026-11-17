## ADDED Requirements

### Requirement: `verification/FR-1302` - a person's test rewrite is the baseline for its file

For each test file the `Gatehouse.SourceRules.TestIntegrity` rule
judges, it SHALL find the last commit between the base and HEAD that
touched the file and is a person commit: it has one parent and carries
the trailers `Approved-By: person`, `Approval-Rule: by-name` and a
non-empty `Person:`. When there is one, the rule SHALL count the file's
removed and added assertion lines, and judge whether the file changed
with no implementation file, over the range from that commit to the
work tree instead of from the base (`verification/FR-1002`), so a later
agent commit does not move the baseline back. With no such commit the
base stays the baseline. Each file SHALL be measured on its own. The
step SHALL name each file it measured from a person commit, with the
commit and the `Person:` value.

#### Scenario: a person's rewrite does not block a later agent commit {#verification/FR-1302/S1}
- **GIVEN** a lane with a person commit that removes 42 assertion lines from a test file and adds 10, and no later change to that file
- **WHEN** an agent commits another file and the step runs
- **THEN** the step finds nothing for that file and names the person commit it measured from

#### Scenario: an agent edit after the person commit is still measured {#verification/FR-1302/S2}
- **GIVEN** the lane of S1 and an agent diff that removes three more assertion lines from that file and adds one
- **WHEN** the step runs
- **THEN** the step blocks naming the file and the counts 3 and 1, measured from the person commit

#### Scenario: trailers alone must be complete {#verification/FR-1302/S3}
- **GIVEN** the lane of S1 with the person commit's message carrying `Approved-By: orchestrator`, or `Approved-By: person` without `Approval-Rule: by-name`, or an empty `Person:`
- **WHEN** an agent commits another file and the step runs
- **THEN** the step blocks that file as `verification/FR-1002/S1` says, measured from the base

#### Scenario: files are measured one by one {#verification/FR-1302/S4}
- **GIVEN** a person commit that rewrites test file A, then an agent commit that removes assertion lines from test file B, which no person commit touched
- **WHEN** the step runs
- **THEN** file A is measured from the person commit and file B from the base, so the step blocks B and not A

#### Scenario: an agent commit after the person commit keeps the person baseline {#verification/FR-1302/S5}
- **GIVEN** the lane of S1 and a later agent commit that edits the same file, adding as many assertion lines as it removes
- **WHEN** an agent commits again and the step runs
- **THEN** the step finds nothing for that file and still names the person commit
