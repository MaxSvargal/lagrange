# Design

A lane branch is a branch that is not the base `gate_base` prints
(`mix gatehouse.base --ref`). A detached HEAD, or a base the command cannot
print, is not a lane: today's behaviour holds, the hook never guesses.
`gate-lib.sh` gains `on_lane/1` (exit 0 on a lane).

- `precommit.sh`: on a lane the red-verdict refusal and the inconclusive
  re-run are skipped; `readonly` and `test_integrity` still run.
- `background-gate.sh`: on a lane `queue` returns before it writes a want
  file.
- `pre-commit` (git hook): for `GATEHOUSE_ACTOR=agent` or `runner` on a lane, run
  `mix gatehouse.step readonly` and `test_integrity` and exit with the first
  failure; no `gatehouse.run`, no verdict. `runner` does the same (below);
  `orchestrator` keeps the full gate.

The hand-back is unchanged: `mix precommit` on the head records the verdict
that `gatehouse.lane.push` and the lander read. The lane protocol skill says
so: no gate per task, one `mix precommit` at the end, fix all findings, one
more commit.

## Loop runner

The owner widened the order on 2026-12-07 (translated from Russian):
"everything is done for loops by default". The loop runner is the main
target.

Today the runner checks after every turn with `Lagrange.Loop.Gate.check/4`
and commits the task with `GATEHOUSE_ACTOR=runner`, so the `pre-commit` hook
runs `Gatehouse.CommitGate` and reuses or earns the full precommit verdict
on the tree. The finish gate (`finish_change` in `Lagrange.Loop.Runner`)
already runs the full gate once more at the end, repairs up to `repairs`
and `finish_repairs`, then parks.

New rule:

- A task commit by the runner on a lane branch runs only the guards
  (`readonly`, `test_integrity`, protected paths, the contract guard) and
  records no verdict, as `testing/FR-2064` states for an agent.
- What the runner uses as a task's check now that the per-task verdict is
  gone: the task's own Verify tests, run on the task commit, plus the guards.
  A red Verify goes back to the coder as today's repair prompt does.
- At the end of the run, or of a batch of `batch_tasks` tasks, the runner
  runs one full precommit on the head through the existing finish gate. All
  its findings go to the coder in one fix turn; the gate reruns until it is
  green or the `repairs`, `finish_repairs` and park limits stop it.
- Landing keeps its recorded green verdict on the head as the single gate.

The loop tasks come first, the lane tasks after: the loop side removes more
runs per run and owns the shared `pre-commit` change.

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
