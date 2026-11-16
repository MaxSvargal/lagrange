## ADDED Requirements

### Requirement: `coding-loop/FR-471` - the agent CLI runs with the config dir the loop names and is checked signed in first

The default account of `coding-loop/FR-240`, used when the host profile
names no `accounts:`, SHALL run each turn with `CLAUDE_CONFIG_DIR` set to
`loop: [config_dir:]` (default `~/.claude` of the user the loop runs as),
never with the value of the process that started the loop, and the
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
- **THEN** the agent's environment holds `CLAUDE_CONFIG_DIR` naming `.claude` under the loop user's home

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
`Gatehouse.OpenSpec.TaskCommit.message/3`, SHALL be TEXT alone, with no change or task prefix (the `Change:` and `Task:` trailers carry them), TEXT being, in this order, the `--subject` option of `mix gatehouse.openspec.task_commit`, the task's `{subject: TEXT}` marker, the `subject` field of the loop's closing note, or the first sentence of the task's first line, cut at a word
boundary to at most 50 characters, so the subject is within the 72 characters the commit-msg hook allows for any change name; the trailers `Change:` and `Task:` SHALL
follow as before. When the repository's commit-msg hook refuses the
commit, `mix gatehouse.openspec.task_commit` SHALL exit non-zero with
the hook's reason and SHALL name `--subject` and the `{subject:}` marker
as the ways to give another subject, and nothing SHALL be committed.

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
- **WHEN** `mix gatehouse.openspec.task_commit c 2.1` runs
- **THEN** it exits non-zero naming the hook's reason, `--subject` and `{subject:}`, and HEAD is unchanged
