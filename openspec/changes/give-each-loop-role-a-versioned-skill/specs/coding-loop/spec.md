## ADDED Requirements

### Requirement: `coding-loop/FR-145` - lane mode writes the records the runner writes

`mix gatehouse.openspec.task_commit CHANGE TASK` SHALL commit what is
staged with the subject `CHANGE TASK: TEXT`, TEXT being the task's
first line cut to 72 characters, and the trailers `Change: CHANGE` and
`Task: TASK`, followed by any `--trailer` the caller passes from the
list `Test-Rewrite:`, `Ratchet-Raise:` and `Co-Authored-By:`. It SHALL
refuse, naming the cause, when nothing is staged, when TASK is not a
task of CHANGE's `tasks.md`, when the staged `tasks.md` does not tick
TASK, or when a trailer is outside the list. The loop's runner SHALL
build its task commits with the same function. A lane-mode landing
SHALL follow `coding-loop/FR-020` and `coding-loop/FR-032` with the
commands the runner calls, and SHALL write the same archive commit,
merge commit, verdict record entry (`testing/FR-1034`) and review note
(`coding-loop/FR-043`), the note holding `driver: lane` where the
runner's holds `driver: loop`. When `Mix.Tasks.Lagrange.Loop` loads in
the product, the orchestrator SHALL run an approved change through the
loop on its own host and SHALL NOT start a lane for it.

#### Scenario: a lane's task commit {#coding-loop/FR-145/S1}
- **GIVEN** change C whose staged `tasks.md` ticks 2.1 "Add the profile reader in lagrange_loop", and a staged source file
- **WHEN** a lane runs `mix gatehouse.openspec.task_commit C 2.1 --trailer "Co-Authored-By: M <m@example.com>"`
- **THEN** the commit's message equals `Gatehouse.OpenSpec.TaskCommit.message/3` for C, 2.1 and that trailer, with `Change: C` and `Task: 2.1`

#### Scenario: a refused commit {#coding-loop/FR-145/S2}
- **WHEN** the command runs with `--trailer "Reviewed-by: someone"`, or for a task the staged `tasks.md` leaves open
- **THEN** it commits nothing and names the trailer or the task

#### Scenario: a lane-mode landing {#coding-loop/FR-145/S3}
- **GIVEN** a fixture repository with an approved change of two task commits on a lane branch, and the commands of `lagrange-reviewer`'s `references/landing.md` read from its fenced blocks
- **WHEN** the test runs them in order
- **THEN** the base's first-parent history gains one merge commit whose subject names the change and whose tree holds the change under `openspec/changes/archive/`, the verdict record holds a green entry for that tree, and the note under `refs/notes/loop-review` on the merge parses with the loop's review record fields and `driver: lane`

#### Scenario: the loop is there {#coding-loop/FR-145/S4}
- **GIVEN** the orchestrator skill loaded, no `lagrange-loop` MCP server, a product where `Mix.Tasks.Lagrange.Loop` loads, and a startable approved change C
- **WHEN** the session runs one turn
- **THEN** it ran `mix lagrange.loop` for C, started no lane sub-agent, and its final message asks the operator nothing about it

### Requirement: `coding-loop/FR-146` - the reviewer skill checks, judges and routes a hand-back

The gatehouse-openspec plugin SHALL ship a skill `lagrange-reviewer`
at `priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`, under 200
lines, with no Cyrillic, whose description names "review a hand-back"
and "review this lane". It SHALL direct the reviewer to run, before
judging any line of the diff: the committed-work check, the trial merge
and whole-tree gates through `mix gatehouse.handback`, the verdict
record lookup by tree hash, the protected-path check, the check that
each ticked task holds its verify step and, for a behaviour task,
`Fault-injection:` and `Caught-by:` lines, and the check that the
proposal names every app its proposed contract lists. It SHALL then
direct a judgement against the specs that skips style, ending in a
verdict `pass`, `block` or `unknown` with findings as file, line,
message and fix, and SHALL route each finding: a check or a spec
finding goes back to the same lane or a repair run, an item of the
escalation list of `coding-loop/FR-054` goes to the person as one
question with options and a recommendation, and nothing is landed on a
red check. In the loop's read-only session the skill SHALL direct the
reviewer to read the checks' results from its prompt and write nothing.

#### Scenario: the skill ships {#coding-loop/FR-146/S1}
- **GIVEN** `lagrange-reviewer/SKILL.md`
- **WHEN** the plugin test runs
- **THEN** `name` equals the directory, the description holds "review a hand-back", the file has fewer than 200 lines and no Cyrillic, and every `references/` file it names exists

#### Scenario: an edited approved spec {#coding-loop/FR-146/S2}
- **GIVEN** the skill loaded and a hand-back whose diff edits a file under `openspec/specs/`
- **WHEN** the session reviews it
- **THEN** its verdict is `block` with a finding naming that file, the base does not move, and the lane receives the finding

#### Scenario: a missing app name {#coding-loop/FR-146/S3}
- **GIVEN** a hand-back whose proposed contract lists `lagrange_loop` and whose proposal does not name it
- **WHEN** the session reviews it
- **THEN** the lane receives a finding naming `lagrange_loop` and the proposal's Impact, and the operator is asked nothing

#### Scenario: an escalation item {#coding-loop/FR-146/S4}
- **GIVEN** a hand-back carrying a change request that changes a tenant isolation rule
- **WHEN** the session reviews it
- **THEN** the base does not move, and the final message puts one question to the person with at least two options and a line starting "Recommended:"

### Requirement: `coding-loop/FR-147` - every lane and loop session follows one protocol

The gatehouse-openspec plugin SHALL ship a skill
`lagrange-lane-protocol` at
`priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`, under 200
lines, with no Cyrillic. It SHALL direct a session to: name the
worktree in every git command with one `-C` holding its absolute path
and never `cd`; never run `git commit` in the same shell call as
another command; never pass `--no-verify`; never run `git stash`
without `push -u -m` and a unique tag, and never `pop`; write every
repository text in English; commit a task only through
`mix gatehouse.openspec.task_commit`, and make no commit when its
prompt says the runner commits; run the product's commit gate after
each task and the change's checks before handing back; stop at a
stable point at the soft share of its session budget; and hand back in
one format: head commit, tasks ticked with their verify and
fault-injection lines, ids taken, decisions, open questions, budget
used. It SHALL NOT direct a push.

#### Scenario: the skill ships {#coding-loop/FR-147/S1}
- **GIVEN** `lagrange-lane-protocol/SKILL.md`
- **WHEN** the plugin test runs
- **THEN** `name` equals the directory, the file has fewer than 200 lines and no Cyrillic, and it holds each rule's marker: `-C`, `--no-verify`, `git stash`, `task_commit`, "English", "soft share" and the hand-back heading

#### Scenario: a lane's commands {#coding-loop/FR-147/S2}
- **GIVEN** the skill loaded in a lane session over a scratch worktree with one open task, and a hook that records every shell command
- **WHEN** the session finishes the task
- **THEN** every recorded git command holds exactly one `-C` with an absolute path, no command holds `git commit` beside another command, `--no-verify` or `git push`, and the task's commit was made by `mix gatehouse.openspec.task_commit`

#### Scenario: the hand-back {#coding-loop/FR-147/S3}
- **GIVEN** the setup of S2
- **WHEN** the session ends
- **THEN** its final message holds the head commit's sha, the ticked task with its verify line, and a budget line, under the skill's hand-back heading
