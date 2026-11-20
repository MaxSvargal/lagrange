## ADDED Requirements

### Requirement: `coding-loop/FR-471` - the agent CLI runs with the config dir the loop names and is checked signed in first

The default account of `coding-loop/FR-240`, used when the host profile
names no `accounts:`, SHALL run each turn with `CLAUDE_CONFIG_DIR` set to
`loop: [config_dir:]`, or unset when it names none, so the CLI reads its
default `~/.claude` of the user the loop runs as, never with the value of the process that started the loop, and the
account's limit holds and the loop's skill install SHALL read the same
dir. Before a change's first coder turn, with the checks of
`coding-loop/FR-021`, the loop SHALL run the agent's sign-in check
(`claude auth status --json` for the CLI agent) with the environment of
each account the turn may use. When no account reports signed in
(`loggedIn: true`), the loop SHALL refuse the start with a non-zero exit,
naming each config dir it checked, its status and its sign-in command,
and SHALL park no run and spend no coder turn. An account whose agent
cannot report its sign-in SHALL count as signed in, as
`mix lagrange.loop doctor` prints it unknown.

#### Scenario: a caller's config dir does not leak into the turn {#coding-loop/FR-471/S1}
- **GIVEN** a host profile with no `accounts:`, `loop: [config_dir: "/srv/loop/.claude"]`, and the loop started from a shell with `CLAUDE_CONFIG_DIR=/home/person/.claude-work`
- **WHEN** a coder turn starts
- **THEN** the agent's environment holds `CLAUDE_CONFIG_DIR=/srv/loop/.claude`, and the account's limit hold and skill install read `/srv/loop/.claude`

#### Scenario: the default is the loop user's home {#coding-loop/FR-471/S2}
- **GIVEN** no `config_dir:` and the loop started with `CLAUDE_CONFIG_DIR=/tmp/other` set
- **WHEN** a coder turn starts
- **THEN** the agent's environment unsets `CLAUDE_CONFIG_DIR`, so the CLI reads its own default `.claude` under the loop user's home, and the account's limit hold reads that dir

#### Scenario: a signed-out account refuses the start loudly {#coding-loop/FR-471/S3}
- **GIVEN** the profile of S1 and a scripted agent whose sign-in check reports `loggedIn: false` for `/srv/loop/.claude`
- **WHEN** a person runs a change
- **THEN** the loop exits non-zero naming `/srv/loop/.claude`, `loggedIn: false` and `CLAUDE_CONFIG_DIR=/srv/loop/.claude claude /login`, no coder turn ran, and the store holds no waiting run

#### Scenario: one signed-in account is enough {#coding-loop/FR-471/S4}
- **GIVEN** a profile with accounts `a` and `b`, `a` reporting signed out and `b` signed in
- **WHEN** a person runs a change
- **THEN** the start passes, the start event names `a` as signed out, and every turn runs on `b`

#### Scenario: an agent that cannot report sign-in does not block {#coding-loop/FR-471/S5}
- **GIVEN** the profile of S1 and an agent whose sign-in check answers unknown
- **WHEN** a person runs a change
- **THEN** the start passes and the start event names the dir as unknown

## MODIFIED Requirements

### Requirement: `coding-loop/FR-237` - a task commit's subject is a short sentence

The subject of a task commit, written for the loop and for a lane by
`Gatehouse.OpenSpec.TaskCommit.message/3`, SHALL be TEXT alone, with no
other prefix (the `Change:` and `Task:` trailers carry the change and
the task), TEXT being, in this order, the first sentence of the
`--subject` option of `mix gatehouse.openspec.task_commit`, of the task's
`{subject: TEXT}` marker or of the `subject` field of the loop's closing
note, cut at a word boundary to at most 50 characters, or else the
change's title followed by the task id. The change's title SHALL be the
change name without a leading run of digits and its hyphen, hyphens read
as spaces and the first letter capitalised, cut at a whole word so that
the subject is at most 50 characters, with trailing dangling words
removed. A commit of several tasks SHALL take the title followed by
`<first id> to <last id>`. The subject SHALL never be derived from the
task's text. When the repository's commit-msg hook refuses the commit,
`mix gatehouse.openspec.task_commit` SHALL exit non-zero with the hook's
reason and SHALL name `--subject` and the `{subject:}` marker as the ways
to give another subject, and nothing SHALL be committed.

#### Scenario: the sentence is cut at a word {#coding-loop/FR-237/S1}
- **GIVEN** a task given the subject "Prove the test kit under rootless, after 3.5. As each account starts it runs more" by `--subject`
- **WHEN** its commit message is built
- **THEN** the subject is `Prove the test kit under rootless, after 3.5`, and a longer given sentence ends at the last whole word within 50 characters

#### Scenario: the loop writes it {#coding-loop/FR-237/S2}
- **GIVEN** a loop run of a task with a long text and a closing note with no `subject`
- **WHEN** the task commits
- **THEN** the commit subject is the change's title and the task id, the same subject a lane's `mix gatehouse.openspec.task_commit` writes for that task

#### Scenario: every open change name fits the hook {#coding-loop/FR-237/S3}
- **GIVEN** every change name under `openspec/changes` including the longest, and task ids `1.1` and `12.10`
- **WHEN** `TaskCommit.message/3` builds each message with no subject given
- **THEN** every subject is 50 characters or fewer, ends in the task id, and the repository's commit-msg hook accepts it

#### Scenario: an option gives an English subject for a task in another language {#coding-loop/FR-237/S4}
- **GIVEN** a fixture repository whose commit-msg hook refuses a subject holding a character outside ASCII, as a product hook refuses text in another language, and a staged task 2.1 whose text starts with such a character
- **WHEN** a person runs `mix gatehouse.openspec.task_commit c 2.1 --subject "Add the stock check"`
- **THEN** the commit is made with the subject `Add the stock check` and the trailers `Change: c` and `Task: 2.1`

#### Scenario: a marker gives the subject {#coding-loop/FR-237/S5}
- **GIVEN** the repository of S4 and task 2.1 carrying `{subject: Add the stock check}`
- **WHEN** `mix gatehouse.openspec.task_commit c 2.1` runs, and when the loop commits the same task
- **THEN** both commits have the subject `Add the stock check`, and the marker is not in the subject

#### Scenario: the closing note gives the subject in the loop {#coding-loop/FR-237/S6}
- **GIVEN** the repository of S4, task 2.1 with no marker, and a coder whose closing note holds `subject: Add the stock check`
- **WHEN** the loop commits the task
- **THEN** the commit subject is `Add the stock check`

#### Scenario: a refused subject names the ways out {#coding-loop/FR-237/S7}
- **GIVEN** the repository of S4 and task 2.1 with no marker
- **WHEN** `mix gatehouse.openspec.task_commit c 2.1 --subject` runs with a subject holding a character outside ASCII
- **THEN** it exits non-zero naming the hook's reason, `--subject` and `{subject:}`, and HEAD is unchanged

#### Scenario: a numbered change name loses its number {#coding-loop/FR-237/S8}
- **GIVEN** change `08-add-notifications-and-integration-framework` and its task 5.3
- **WHEN** its commit message is built with no subject given
- **THEN** the subject is `Add notifications and integration framework 5.3`

#### Scenario: a long change name is cut at a whole word {#coding-loop/FR-237/S9}
- **GIVEN** change `fix-three-product-lane-tooling-defects-found-on-1115` and its task 3.6
- **WHEN** its commit message is built with no subject given
- **THEN** the subject is `Fix three product lane tooling defects found 3.6`, 50 characters or fewer, with no dangling `on`

#### Scenario: a task in another language commits with no subject given {#coding-loop/FR-237/S10}
- **GIVEN** the repository of S4, change `add-stock-check` and its staged task 2.1 whose text is in Russian, with no marker
- **WHEN** `mix gatehouse.openspec.task_commit add-stock-check 2.1` runs
- **THEN** the commit is made with the subject `Add stock check 2.1`, and the hook accepted it

#### Scenario: several tasks name the first and the last {#coding-loop/FR-237/S11}
- **GIVEN** change `pace-calls-per-connection` with tasks 1.1, 1.2 and 2.1 newly ticked and staged
- **WHEN** `TaskCommit.commit_ticked/4` commits them with no subject given
- **THEN** the subject is `Pace calls per connection 1.1 to 2.1`, and a `Task:` trailer names each task

#### Scenario: no subject given, the change title and task id {#coding-loop/FR-237/S12}
- **GIVEN** change `deliver-outbound-messages-with-receipts` and its task 2.1 "Write `platform/FR-297/S1` to `S3` first in `test/delivery_retry_test.exs`; then add the backoff"
- **WHEN** its commit message is built with no option, marker or note
- **THEN** the subject is `Deliver outbound messages with receipts 2.1`
