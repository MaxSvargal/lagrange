## MODIFIED Requirements

### Requirement: `coding-loop/FR-033` — each coder session starts fresh from a handoff the loop builds

Each batch (`coding-loop/FR-051`) SHALL start a new coder session; only
a later task of the same batch, the repairs of `coding-loop/FR-004` and
the answer of `coding-loop/FR-005` SHALL resume one. Before each task's
first turn the runner SHALL hold a check of the current tree: the
previous task's passing check when the tree's hash is unchanged, and
otherwise a new run of the task's check. A session's first prompt SHALL
hold a handoff the loop builds from files and git, not from a
transcript: the change's files, the newest 20 of the run's branch's own
commits since the base, the count of the older ones with the command that
lists them, the ticked and open tasks, that check's findings, and the
closing note of the last task the previous session closed, as written
within 3000 bytes and past them with each field cut to its share. The loop SHALL NOT
ask a model to summarise a session and SHALL NOT send the agent CLI a
compaction; the closing notes are the only summary that crosses a
session boundary. Each task SHALL end with a final JSON answer, validated
against the loop's schema, holding a closing note (what was done, what
is fragile, what is next), stored as a run event. At each task boundary
the runner SHALL run the task's check, commit the task on its change's
branch and tick it before it sends the session the next task. Every
session of one role SHALL start with the same system prompt and tool
set, and every prompt SHALL put its fixed text before the text of the
task. A task that parks SHALL end its session's batch, keep that session
for its answer, and leave the worktree at the branch tip, with its diff
kept under a ref of its run that the answer restores before its session
resumes.

#### Scenario: the next session's handoff {#coding-loop/FR-033/S1}
- **GIVEN** task 1.1 converged with a closing note and its session's batch ended
- **WHEN** task 1.2's run starts
- **THEN** its coder runs in a new session in the same worktree and branch, and its first prompt holds the branch's log since the base and 1.1's closing note

#### Scenario: a red tree at the start {#coding-loop/FR-033/S2}
- **GIVEN** a tree whose check fails before task 1.2's first turn
- **WHEN** task 1.2 starts
- **THEN** its first prompt holds that check's findings, and the task is committed only after a check passes on the whole tree

#### Scenario: a parked task's diff {#coding-loop/FR-033/S3}
- **GIVEN** task 2.1 parks with an uncommitted diff and task 2.2 is open
- **WHEN** task 2.2 starts and a person later answers 2.1
- **THEN** 2.2 starts in a new session on the branch tip without 2.1's diff, and 2.1's session resumes on a tree holding its diff again

#### Scenario: one prefix per role {#coding-loop/FR-033/S4}
- **WHEN** the coders of two sessions start
- **THEN** both invocations carry the same system prompt and tool set, and differ only in the prompt

#### Scenario: a task boundary inside a session {#coding-loop/FR-033/S5}
- **GIVEN** a batch of tasks 1.1 and 1.2 in one session
- **WHEN** 1.1's closing note validates and its check passes
- **THEN** the branch holds 1.1's commit with 1.1 ticked before the session receives 1.2's prompt, and the check is not run again on the same tree before 1.2's first turn

#### Scenario: no summary between sessions {#coding-loop/FR-033/S6}
- **WHEN** a session's batch ends and the next task starts a new session
- **THEN** no model turn ran between the two sessions, and the new session's first prompt holds the last closing note as the old session wrote it

#### Scenario: a branch far ahead of its base {#coding-loop/FR-033/S7}
- **GIVEN** a branch with 4002 commits of its own since the base and a closing note of a few words
- **WHEN** the handoff is built
- **THEN** it lists the newest 20, then "and 3982 more" with the `git log` command that lists them, and holds the note as written

### Requirement: `coding-loop/FR-279` - a session's prompt stays inside its budget

No prompt the loop sends SHALL grow with the repository, a log, a diff or
a note: each part SHALL be bounded where it is built, a list at 20 items
and a text at a fixed size, and a cut part SHALL name the count or size
left out and the command or path that shows the whole. A session's first
prompt SHALL stay within 40000 bytes, so that it opens under 40000 tokens
with the tools and project rules it is sent with.

A prompt that lists findings SHALL list at most the first 20, each on
one line of at most 300 characters, followed by the count of the rest
and the gate log that holds them. A turn that halts at the hard limit
with no tool call and a start context at or over the session budget
SHALL park its task `blocked`, with an ask that names the prompt's size
and the budget, and SHALL NOT ask for continue, split or rewrite.

#### Scenario: a start check of many findings {#coding-loop/FR-279/S1}
- **GIVEN** a start check that reports 1360 findings with a gate log
- **WHEN** the loop starts the task's session
- **THEN** the first prompt lists 20 findings, says "and 1340 more findings" and names the gate log

#### Scenario: a first prompt over the budget {#coding-loop/FR-279/S2}
- **GIVEN** a session budget of 220000 tokens
- **WHEN** the first turn halts at a start context of 223872 tokens with no tool call

#### Scenario: every prompt kind on a grown repository {#coding-loop/FR-279/S3}
- **GIVEN** a branch log of 4000 commits, a 2 MB check log, a diff of 3000 files, a closing note over 200 KB and 1360 findings
- **WHEN** the prompt of every turn kind of the loop and of the weekly review is built
- **THEN** each is at most 40000 bytes
