# Design

A lane branch is a branch that is not the base `gate_base` prints
(`mix gatehouse.base --ref`). A detached HEAD, or a base the command cannot
print, is not a lane: today's behaviour holds, the hook never guesses.
`gate-lib.sh` gains `on_lane/1` (exit 0 on a lane).

- `precommit.sh`: on a lane the red-verdict refusal and the inconclusive
  re-run are skipped; `readonly` and `test_integrity` still run.
- `background-gate.sh`: on a lane `queue` returns before it writes a want
  file.
- `pre-commit` (git hook): for `GATEHOUSE_ACTOR=agent` on a lane, run
  `mix gatehouse.step readonly` and `test_integrity` and exit with the first
  failure; no `gatehouse.run`, no verdict. `runner` and `orchestrator` keep
  the full gate.

The hand-back is unchanged: `mix precommit` on the head records the verdict
that `gatehouse.lane.push` and the lander read. The lane protocol skill says
so: no gate per task, one `mix precommit` at the end, fix all findings, one
more commit.

## Loop runner

The runner commits each task with `GATEHOUSE_ACTOR=runner`, so its task
commit runs the full gate through `Gatehouse.CommitGate`, and the runner
reads that verdict as the task's check (`coding-loop` task records). The
same rule could apply, but the check is also how the loop decides to go to
the next task or ask the agent for a fix, so it needs its own change:
a loop run would have to run `mix precommit` at the end of its last turn.
Not done here.

## Forward review

### Related changes

- `build-a-landing-lane-only-when-it-lands`: independent; both shorten a lane.

### Options

Two-way door: the rule is three guarded branches in shell; reverting is
deleting `on_lane`. Rejected: a setting to turn it off per project; the base
branch already keeps the old behaviour.

### Load and time budget

A lane commit loses a detached precommit run (median 235 s). It gains one
`mix gatehouse.base --ref` call per commit in the hooks.

### Complexity

One shell function and three call sites.

### Resource bounds

None new; one `mix gatehouse.base --ref` per commit.

### Recursion and re-entry

n/a: the hook starts no commit.

### Failure and degraded mode

A base that cannot be read, or a detached HEAD, is not a lane: today's
grading holds.

### Security and tenancy

The security guards (`readonly`, `test_integrity`, protected paths, the
contract guard) run on every commit. A lane's tree is still graded in full
before `lane.push` and the landing.

### Public interface

No key, no flag. Compatible.

### Observability

The pre-commit hook prints that a lane commit runs the guards only.

### Second and third step

The loop runner's task commit (see above) is the next step.

### Grounding

`packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh:1-112`,
`packages/gatehouse_openspec/priv/claude_plugin/scripts/background-gate.sh:1-46`,
`packages/gatehouse/priv/githooks/pre-commit:100-160`,
`packages/gatehouse/lib/gatehouse/commit_gate.ex:1-40`.
