## ADDED Requirements

### Requirement: `verification/FR-9170` - the readonly step passes a staged approval

The `readonly` step SHALL pass a read-only path of an open change that is staged and not committed when `Gatehouse.OpenSpec.Approve`, replayed over a copy of HEAD for every open change the index touches, writes exactly the staged content, and the actor is one that may approve. One path outside those changes, or one path whose content differs, SHALL leave every read-only path of that index a finding.

#### Scenario: two approvals staged together pass {#verification/FR-9170/S1}
- **GIVEN** two open changes whose proposals are in HEAD, both approved by `Gatehouse.OpenSpec.Approve` and staged
- **WHEN** the step runs for a person
- **THEN** it holds no finding

#### Scenario: one changed byte refuses both {#verification/FR-9170/S2}
- **GIVEN** the same index with one more line in the second contract, and another with a file of `lib/` beside the approvals
- **WHEN** the step runs for a person
- **THEN** each names both contracts

#### Scenario: an agent's index stays refused {#verification/FR-9170/S3}
- **GIVEN** the index of S1
- **WHEN** the step runs for an `agent` and for a `runner`
- **THEN** each names both contracts

### Requirement: `verification/FR-9171` - an amendment may repeat approved rows

When a change holds an approved contract, the entry rules of `verification/FR-1046` SHALL NOT judge a scenario row of its proposed contract that equals the approved row in id, test and app. Every other row SHALL be judged as before.

#### Scenario: an approved contract test is repeated {#verification/FR-9171/S1}
- **GIVEN** an approved contract with a row whose test lies in `contract/`, and a proposal that repeats it and adds a row under `test/`
- **WHEN** the check runs
- **THEN** it holds no finding

#### Scenario: a changed or new row is judged {#verification/FR-9171/S2}
- **GIVEN** a proposal that moves the approved row to another `contract/` file, and one that adds a new row there
- **WHEN** the check runs
- **THEN** each row is named

### Requirement: `verification/FR-9172` - one approval of several changes is one commit, checked in advance

`mix gatehouse.openspec.approve CHANGE... --commit` SHALL commit every named change it approves in one commit with one run of the commit's gate, and SHALL first commit the proposals of those changes that HEAD lacks. `--check` SHALL also make that commit on a throwaway clone with its hooks on, SHALL print what the gate refuses and exit non-zero, and SHALL leave the working tree, the index and the refs as they were. When the commit is refused, the command SHALL restore the files and the index it changed.

#### Scenario: a gate red for the want of all of them {#verification/FR-9172/S1}
- **GIVEN** three changes, a commit hook that is red until all three contracts are approved, and proposals not committed
- **WHEN** they are approved with `--commit`
- **THEN** one commit holds the three proposals, the next the three contracts, and the hook ran once for the approval

#### Scenario: the dry run names the commit's refusal {#verification/FR-9172/S2}
- **GIVEN** two changes each approvable alone and a commit hook that refuses them together
- **WHEN** they are approved with `--check`
- **THEN** the command exits non-zero with the hook's text

#### Scenario: the dry run leaves nothing {#verification/FR-9172/S3}
- **GIVEN** a working tree with an uncommitted proposal and a staged file
- **WHEN** `--check` ends, green or red
- **THEN** `git status` and `git for-each-ref` read as before

#### Scenario: a refused commit is undone {#verification/FR-9172/S4}
- **GIVEN** a commit hook that is red
- **WHEN** two changes are approved with `--commit`
- **THEN** both proposals are where they were, neither status changed, and a second run after the hook turns green approves both
