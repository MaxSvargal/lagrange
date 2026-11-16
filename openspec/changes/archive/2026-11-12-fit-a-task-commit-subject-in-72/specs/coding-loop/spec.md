## MODIFIED Requirements

### Requirement: `coding-loop/FR-237` - a task commit's subject is a short sentence

The subject of a task commit, written for the loop and for a lane by
`Gatehouse.OpenSpec.TaskCommit.message/3`, SHALL be TEXT alone, with no change or task prefix (the `Change:` and `Task:` trailers carry them), TEXT being the first sentence of the task's first line, cut at a word
boundary to at most 50 characters, so the subject is within the 72 characters the commit-msg hook allows for any change name; the trailers `Change:` and `Task:` SHALL
follow as before.

#### Scenario: the sentence is cut at a word {#coding-loop/FR-237/S1}
- **GIVEN** a task "Prove the test kit under rootless, after 3.5. As each account starts it runs more"
- **WHEN** its commit message is built
- **THEN** the subject is `Prove the test kit under rootless, after 3.5`, and a longer sentence ends at the last whole word within 50 characters

#### Scenario: every open change name fits the hook {#coding-loop/FR-237/S3}
- **GIVEN** every change name under `openspec/changes` including the longest, and a task text of 90 characters
- **WHEN** `TaskCommit.message/3` builds each message
- **THEN** every subject is 72 characters or fewer, and the commit-msg hook accepts it

#### Scenario: the loop writes it {#coding-loop/FR-237/S2}
- **GIVEN** a loop run of a task with a long text
- **WHEN** the task commits
- **THEN** the commit subject is the short subject

