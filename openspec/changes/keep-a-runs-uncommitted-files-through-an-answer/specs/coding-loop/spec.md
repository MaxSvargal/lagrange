## ADDED Requirements

### Requirement: `coding-loop/FR-790` - an answer keeps the run's uncommitted files and names them

When `mix lagrange.loop answer RUN TEXT` finds uncommitted or untracked files
in the run's worktree, it SHALL NOT refuse for them. Before it switches the
branch and restores the kept diff (`coding-loop/FR-005`), it SHALL save the
worktree's whole tree as a commit on its HEAD under
`refs/loop/RUN8/TASK-uncommitted` and clean the worktree. After the restore
it SHALL apply the saved commit on top, uncommitted. The answer's output and
its `worktree_restored` event SHALL name each saved file and the ref. A saved
file that conflicts with the kept diff SHALL go to the answer's turn as a
conflict (`coding-loop/FR-382`) whose text names the file and the ref, and
the worktree SHALL hold no conflict markers outside that turn. When the
saved tree equals the kept diff's tree, the answer SHALL skip the restore and
print that the kept diff was already on the worktree. No file SHALL be
discarded. `loop: [answer_keeps_uncommitted: false]` SHALL keep today's
refusal.

#### Scenario: an uncommitted tasks.md edit survives the answer {#coding-loop/FR-790/S1}
- **GIVEN** a parked run whose kept ref changes `lib/a.ex` and whose worktree holds an uncommitted edit of `openspec/changes/C/tasks.md`
- **WHEN** a person runs `answer RUN "go on"`
- **THEN** the answer resumes the coder, the worktree holds both the `lib/a.ex` change and the `tasks.md` edit, uncommitted, and the output names `openspec/changes/C/tasks.md` and `refs/loop/RUN8/TASK-uncommitted`

#### Scenario: a conflicting file goes to the turn {#coding-loop/FR-790/S2}
- **GIVEN** a parked run whose kept ref changes line 3 of `lib/a.ex` and whose worktree holds an uncommitted, different edit of the same line
- **WHEN** a person answers
- **THEN** the coder's turn receives a conflict naming `lib/a.ex` and the saved ref, the ref holds the uncommitted edit, and the answer exits 0

#### Scenario: a restore that already happened is not repeated {#coding-loop/FR-790/S3}
- **GIVEN** a parked run whose worktree already holds exactly its kept diff, uncommitted, after an answer that failed later
- **WHEN** a person answers again
- **THEN** the answer prints that the kept diff was already on the worktree, runs no cherry-pick, and resumes the coder

#### Scenario: the switch keeps today's refusal {#coding-loop/FR-790/S4}
- **GIVEN** the run of S1 and `loop: [answer_keeps_uncommitted: false]`
- **WHEN** a person answers
- **THEN** the answer ends with `uncommitted changes in openspec/changes/C/tasks.md` and the run still waits, as today
