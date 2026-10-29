## ADDED Requirements

### Requirement: `testing/FR-302` — a maintenance pass stays local

The maintenance task SHALL commit ratchet, dependency and map updates on a
new local branch, one commit per job, SHALL leave out a job whose gate
fails and name it in the summary, and SHALL never push, merge or change
the branch it started from.

#### Scenario: a failing bump is left out {#testing/FR-302/S1}
- **WHEN** the in-range dependency bump breaks `precommit`
- **THEN** the branch has no bump commit and the summary names the failure

#### Scenario: nothing is published {#testing/FR-302/S2}
- **WHEN** the task finishes
- **THEN** no remote ref and no local branch other than `maintenance/<date>` has changed

#### Scenario: a scheduler reads the outcome {#testing/FR-302/S3}
- **WHEN** the task runs with `--json`
- **THEN** standard output is one JSON object naming the branch, each commit and each left-out job with its reason

#### Scenario: a second run the same day or on a dirty tree changes nothing {#testing/FR-302/S4}
- **WHEN** the task runs while `maintenance/<date>` already exists, or while the working tree has uncommitted changes
- **THEN** it exits non-zero naming the branch or the dirty paths
- **AND** no ref and no file changes

#### Scenario: dead functions are deleted one commit each {#testing/FR-302/S5}
- **WHEN** the classification finds two dead functions and deleting the second breaks `precommit`
- **THEN** the branch has one deletion commit for the first, and the summary names the second with the failure
