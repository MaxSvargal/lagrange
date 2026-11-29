## ADDED Requirements

### Requirement: `coding-loop/FR-1933` - a coder's read through Bash is capped

Under `turn_waits: :deny`, the turn-waits hook SHALL hand each Bash call it
does not refuse to a read cap. A command made only of reads (`cat`,
`sed -n`, `head`, `tail`, `nl`, `awk`, `grep`, `egrep`, `rg`, `git grep`,
`git show`, `ls`, `find`, `wc` and the filters `sort`, `uniq`, `cut`, `tr`,
`column`, in a pipeline, a chain or a `for` loop), with no here-document,
no redirect to a file and no command substitution, SHALL be rewritten so
that its output stops at 150 lines, or 60 when its first read is a search
or listing, and one line SHALL follow that names the lines shown, the
lines the command printed and how to read a range. The rewritten command
SHALL end with the original command's exit status. Every other command
SHALL run unchanged.

#### Scenario: a long file read {#coding-loop/FR-1933/S1}
- **GIVEN** a file of 400 lines
- **WHEN** the coder runs `cat` on it, `sed -n '1,400p'` after a `cd`, or `nl` in a `for` loop
- **THEN** the output holds 150 of its lines and one line `[read-cap: 150 of 400 lines shown; read a range: ...]`, and a `head -n 20` prints its 20 lines with no cut line

#### Scenario: a search keeps its status {#coding-loop/FR-1933/S2}
- **GIVEN** the same file
- **WHEN** the coder greps a word on every line, then a word on none, then cats a missing file
- **THEN** the first prints 60 lines and the cut line, the second exits 1 with no output, and the third exits non-zero

#### Scenario: other commands run unchanged {#coding-loop/FR-1933/S3}
- **WHEN** the command runs a test, chains a read with `mix format`, redirects to a file, holds a here-document, edits with `sed -i`, holds a command substitution, follows a log or runs `git status`
- **THEN** the hook prints nothing and exits 0

#### Scenario: refusals come first {#coding-loop/FR-1933/S4}
- **WHEN** the turn-waits hook sees `mix precommit`, then a `grep`, then `mix gatehouse.affected --since HEAD`
- **THEN** the first is refused as `gate`, the second comes back rewritten, and the third runs unchanged

### Requirement: `coding-loop/FR-1934` - the skill is invoked once per coder session

A later task of a coder session's batch SHALL be sent as the coder's
fields without the skill's invocation line: the role, the change, the
task's number and the budget left, then the rest of the later prompt of
`coding-loop/FR-002`.

#### Scenario: the second task of a batch {#coding-loop/FR-1934/S1}
- **GIVEN** a change with tasks 1.1 and 1.2, a worktree that holds `openspec-apply-change`, and a session budget both fit in
- **WHEN** the loop runs both tasks in one session
- **THEN** the first prompt invokes `/openspec-apply-change chg 1.1`, and the second holds no invocation and names `Change: chg` and `Tasks: 1.2`

### Requirement: `coding-loop/FR-1935` - platform-only commands are refused in a coder turn

The turn-waits hook SHALL refuse, with one line naming what to do
instead, a coder's Bash call that runs `mix lagrange.loop`,
`mix host.converge` or `ansible-playbook` (`converge`), `ssh`, `scp` or
`rsync` (`ssh`), or `mix deps.get`, `mix deps.update` or `mix deps.unlock`
(`deps-get`), matched as the `gate` rule matches, so the same words inside
quotes and arguments pass.

#### Scenario: each is refused with what to do instead {#coding-loop/FR-1935/S1}
- **WHEN** the coder runs `mix lagrange.loop rehearse c`, `mix host.converge 130`, `ansible-playbook site.yml`, `ssh gate@HOST ...`, `scp a host:/tmp/`, `mix deps.get` or `mix deps.update ash`
- **THEN** each exits 2 with `turn-waits: RULE refused. Instead: ...`, naming the closing note, `needs_person`, `mix lagrange.focus` or `missing_machine`

#### Scenario: the words in arguments pass {#coding-loop/FR-1935/S2}
- **WHEN** the coder greps for `mix lagrange.loop`, runs `git log --grep deps.get`, echoes a quoted `ssh`, runs `mix lagrange.focus` or `mix deps.tree`, or diffs `lib/ssh_keys.ex`
- **THEN** none is refused

### Requirement: `coding-loop/FR-1936` - one named tool surface for every coding agent

Each loop host SHALL provide one `lagrange` command, installed by the
host role and never copied into a worktree, with five verbs: `task` (the
task pack), `check [PATH...]` (compile with warnings as errors, format
check, the affected or named tests and credo, run on the check host
through the one entry `build-and-test-only-on-the-check-host` provides,
printing only failures, at most 40 lines), `format` (format on the check
host, the patch applied in the worktree), `spec` (openspec check and id
claims) and `search QUERY` (the code index). The coder's `Tools:` line
SHALL name the verbs; the turn-waits rules SHALL refuse a `mix` call in a
slot with the verb that replaces it.

#### Scenario: a check prints only failures {#coding-loop/FR-1936/S1}
- **GIVEN** a worktree with one failing test and one format finding
- **WHEN** the coder runs `lagrange check`
- **THEN** the output holds the failing test's name and first assertion line and the format finding, at most 40 lines, and no passing test

#### Scenario: a slot mix is refused {#coding-loop/FR-1936/S2}
- **WHEN** the coder runs `mix test test/a_test.exs` in a slot
- **THEN** the call is refused naming `lagrange check test/a_test.exs`

### Requirement: `coding-loop/FR-1937` - the platform formats and checks after the turn

After each coder turn with an edit, the runner SHALL run `lagrange format`
and `lagrange check` in the worktree and send only their failures as the
next prompt, and the coder's system prompt SHALL stop asking the coder to
run `mix format` and `mix gatehouse.affected`.

#### Scenario: a formatted, checked turn {#coding-loop/FR-1937/S1}
- **GIVEN** a coder turn that edits `lib/a.ex` unformatted and breaks one test
- **WHEN** the turn ends
- **THEN** the runner's patch formats `lib/a.ex` and the next prompt names the one failing test and no format finding

### Requirement: `coding-loop/FR-1938` - a coder turn starts only when it can edit

Before a coder turn the runner SHALL check that the agent CLI is signed in
and under its limit, that each task the task's `{after:}` names is ticked
by a commit that changes more than `tasks.md`, and that the slot is on the
run's branch; a failed check SHALL be a run event and a wait with its
cause, and no turn SHALL start.

#### Scenario: an unbuilt dependency {#coding-loop/FR-1938/S1}
- **GIVEN** task 2.1 `{after: 1.1}` where 1.1 is ticked by a commit that changes only `tasks.md`
- **WHEN** the loop would start 2.1
- **THEN** no coder turn starts and the run waits on 1.1 with cause `dependency_without_code`

#### Scenario: a signed-out CLI {#coding-loop/FR-1938/S2}
- **GIVEN** an account whose CLI is not signed in
- **WHEN** the loop would start a coder turn on it
- **THEN** no turn starts and the run waits with cause `not_signed_in`

### Requirement: `coding-loop/FR-1939` - a slot coder loads only what it uses

The coder's fixed prompt SHALL NOT name `lagrange-lane-protocol`, the
coder's session SHALL list only its role's skill, and the default coder
skill SHALL be a loop skill of at most 2000 characters that names the
surface of `coding-loop/FR-1936`.

#### Scenario: the slot's first prompt {#coding-loop/FR-1939/S1}
- **WHEN** the loop starts a coder session with the default skill
- **THEN** its prompt holds no `lagrange-lane-protocol`, its skill body is at most 2000 characters and its skill listing names one skill
