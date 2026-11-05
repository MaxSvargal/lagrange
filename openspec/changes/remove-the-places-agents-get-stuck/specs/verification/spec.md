## ADDED Requirements

### Requirement: `verification/FR-1100` - the commit-msg hook repairs layout before it refuses

Before its checks, the `commit-msg` hook SHALL edit the message file in
place to capitalise the subject's first letter, drop one final period
from the subject, and rewrap at 72 columns each body paragraph that has
a line longer than 72. It SHALL leave unchanged trailer lines, indented
lines, a line whose overflow is a single token, comment lines and the
`commit --verbose` diff, and SHALL print one line for each repair it
made. It SHALL still refuse a subject longer than 72 characters, a
placeholder subject, a past-tense opening, a non-blank line 2 and
Cyrillic, and SHALL leave Merge, Revert and autosquash subjects as they
are.

#### Scenario: layout defects are repaired {#verification/FR-1100/S1}
- **GIVEN** a fixture repository with the shipped hooks and a staged change
- **WHEN** it commits with a lowercase subject that ends in a period and a body paragraph with an 80-column line
- **THEN** the commit is made, its subject is capitalised without the period, no body line exceeds 72 columns, the words are those typed, and the output names both repairs

#### Scenario: trailers, indented lines and URLs are kept {#verification/FR-1100/S2}
- **GIVEN** the fixture of S1
- **WHEN** it commits a body holding an 80-column trailer, an indented 80-column line and a line whose overflow is one 90-character URL
- **THEN** the commit is made and those three lines are byte for byte as typed

#### Scenario: judgment is still refused {#verification/FR-1100/S3}
- **GIVEN** the fixture of S1
- **WHEN** it commits with an 80-character subject, then with the subject `Added a thing`
- **THEN** both commits are refused, the message files are not changed, and each refusal ends with a `fix:` line

### Requirement: `verification/FR-1101` - the pre-commit hook formats what is staged

The `pre-commit` hook gatehouse ships SHALL run the project's formatter
once over the staged Elixir source files whose working copy equals their
staged copy, and SHALL stage the result. It SHALL NOT format or stage a
file with unstaged edits; when such a file is not formatted, it SHALL
refuse the commit and name the commands that format and stage it. With
no Elixir source file staged it SHALL exit 0 without starting `mix`.

#### Scenario: a fully staged file is formatted {#verification/FR-1101/S1}
- **GIVEN** a fixture Mix project with the shipped hooks and a staged, unformatted `lib/a.ex` with no unstaged edits
- **WHEN** it commits
- **THEN** the commit is made and the committed `lib/a.ex` passes `mix format --check-formatted`

#### Scenario: unstaged edits are never staged {#verification/FR-1101/S2}
- **GIVEN** the fixture of S1 with an unformatted `lib/b.ex` staged and a further edit to it left unstaged
- **WHEN** it commits
- **THEN** the commit is refused, the index and the working copy of `lib/b.ex` are as they were, and the refusal names `mix format lib/b.ex` and `git add lib/b.ex`

#### Scenario: no Elixir file, no mix {#verification/FR-1101/S3}
- **GIVEN** the fixture of S1 with only a Markdown file staged and a `mix` on the PATH that records its calls
- **WHEN** it commits
- **THEN** the commit is made and `mix` was not started

### Requirement: `verification/FR-1102` - a refusal names its repair

Each refusal of `mix gatehouse.openspec.approve`, `mix
gatehouse.openspec.status`, `mix gatehouse.openspec.ids`, the
`commit-msg` hook and the `pre-commit` hook SHALL end with a line that
starts `fix:` and holds the command that repairs it, or, when no command
does, the path and section of the document that says what to do. The
lines SHALL come from one table, and every refusal key SHALL have a row.

#### Scenario: every refusal key has a fix line {#verification/FR-1102/S1}
- **GIVEN** the refusal keys of `approve`, `status` and `ids`
- **WHEN** a fixture tree triggers each of them
- **THEN** each refusal's last line starts with `fix:` and is not empty

#### Scenario: the commit hooks end with a fix line {#verification/FR-1102/S2}
- **GIVEN** the fixture repository of `verification/FR-1100/S1`
- **WHEN** a commit is refused for each refusal the `commit-msg` and `pre-commit` hooks can give
- **THEN** each refusal's output ends with a line that starts `fix:`

### Requirement: `verification/FR-1103` - an in-progress change is re-approved on request

`mix gatehouse.openspec.approve <change> --reapprove` SHALL approve a
change whose status is `in-progress` on the same conditions as a draft:
strict validation, the status check, the proposed contract, escalation
and the actor rules. It SHALL leave the status `in-progress`. Without
`--reapprove` an in-progress change SHALL be refused as today, with a
`fix:` line naming the flag.

#### Scenario: re-approval keeps the status {#verification/FR-1103/S1}
- **GIVEN** a fixture tree with an in-progress change whose amended `proposed/contract.yaml` is valid
- **WHEN** a person runs `mix gatehouse.openspec.approve <change> --reapprove`
- **THEN** the change's `contract.yaml` is the amended one and its status is `in-progress`

#### Scenario: no flag, no re-approval {#verification/FR-1103/S2}
- **GIVEN** the fixture of S1
- **WHEN** a person runs `mix gatehouse.openspec.approve <change>`
- **THEN** it is refused, nothing is written, and the refusal's `fix:` line names `--reapprove`

#### Scenario: an agent is still refused {#verification/FR-1103/S3}
- **GIVEN** the fixture of S1 and `GATEHOUSE_ACTOR=agent`
- **WHEN** `mix gatehouse.openspec.approve <change> --reapprove` runs
- **THEN** it is refused and nothing is written

### Requirement: `verification/FR-1104` - a subagent does not end its turn on a running job

The gatehouse-openspec plugin SHALL register a `SubagentStop` hook that
reads the transcript named by its input and, when it shows a background
shell the subagent started with neither a completion nor a stop recorded
after it, SHALL block the stop with the job ids and how to wait for or
stop them. When the input's `stop_hook_active` is true, or the
transcript cannot be read, it SHALL let the stop through.

#### Scenario: a running job blocks once {#verification/FR-1104/S1}
- **GIVEN** a fixture transcript in which a background shell started and no completion or stop follows
- **WHEN** the hook runs with `stop_hook_active` false
- **THEN** it blocks and its reason names the job id

#### Scenario: a finished job does not block {#verification/FR-1104/S2}
- **GIVEN** a fixture transcript in which a background shell started and its completion follows
- **WHEN** the hook runs
- **THEN** it lets the stop through

#### Scenario: the hook never loops {#verification/FR-1104/S3}
- **GIVEN** the fixture transcript of S1
- **WHEN** the hook runs with `stop_hook_active` true, and again with a transcript path that does not exist
- **THEN** both times it lets the stop through
