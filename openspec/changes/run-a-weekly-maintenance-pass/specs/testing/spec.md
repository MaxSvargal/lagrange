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
