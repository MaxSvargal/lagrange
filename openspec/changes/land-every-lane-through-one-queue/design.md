## Context

Related changes, and what each leaves to this one:

- `review-and-land-a-finished-change` (approved) owns the runner's
  landing: `coding-loop/FR-020` archives and merges, `FR-032` lands one
  branch at a time by a compare-and-swap of the base, `FR-043` writes the
  review record. Its one-at-a-time rule holds inside one runner; this
  change makes it hold across every orchestrator on the repository.
- `give-each-loop-role-a-versioned-skill` (`coding-loop/FR-145`, `FR-146`)
  wrote `lagrange-reviewer/references/landing.md`, the lane landing in
  six steps. The lander runs those steps; this change does not reorder
  them.
- `hand-back-a-lane-after-a-trial-merge` (`testing/FR-1034`) owns the
  verdict record keyed by tree. The lander runs the hand-back as a step.
- `Gatehouse.HeavyRun` (`testing/FR-935`) seats the lander's finish
  gate like any heavy run.
- `mix lagrange.land` (`coding-loop/FR-249`, `FR-251`) lands named
  branches by hand and merges a moved `origin/main`; `mix gatehouse.push`
  (`verification/FR-1166`) pushes. The lander adds the queue and the
  archive, and pushes nothing.
- `start-and-hand-back-a-lane-by-command` adds the lane report
  (`coding-loop/FR-153`); a returned entry's findings are written there.

### Measurements

- Not measured: how often two finish gates overlap on one repository.

## Decisions

### D1. The queue is files in the common git directory

`git rev-parse --git-common-dir` is the one directory every worktree of
a repository shares. The queue is `lagrange/land/queue/` there, one file
per entry named `<sequence>-<branch with slashes as dashes>.json`,
written by a temporary file and `rename`. The land log is
`lagrange/land/log.jsonl`, appended. Rejected: a git ref per
entry (`refs/land/*`), which orders by name only and carries no lane
path; a server process, which is a daemon to keep alive.

### D2. The lander lock is a file created exclusively, with the start time

`lagrange/land/lander.json` is created with `File.open(path, [:write,
:exclusive])`, so only one creator wins. It holds the pid and the start
time `ps -o lstart= -p PID` prints, as the heavy-run tickets do. A reader
that finds the pid dead, or alive with another start time, removes the
file and tries the exclusive create again; two readers racing on a stale
lock both remove it and only one create succeeds. The lander rewrites the
lock's `heartbeat` after each step so `status` can show what it is doing.

### D3. The lander runs the reference's steps as functions

`Gatehouse.OpenSpec.Land` implements the six steps of `landing.md` as
functions over git and mix, in that order: archive (when D4 says so),
rebase, `mix gatehouse.handback`, `mix prepush` holding a heavy-run seat,
the ancestry check and `merge --no-ff`, the tree check, the review note.
`landing.md` keeps the steps as text for a person landing by hand and
names `mix gatehouse.land` as the normal route. The runner's
`Lagrange.Loop` landing enqueues its change's branch and calls `run`.

### D4. Archive when every task is ticked, except critical

The task ledger (`Gatehouse.OpenSpec.TaskLedger`) reads the lane
branch's `tasks.md`. All ticked and not `critical`: archive in the lane
before the rebase, so a refused archive returns the entry before any
merge. `critical`: land the code; the sweep archives after the review
record holds the person's accept. The sweep enqueues a synthetic entry
for the base itself, so its archive commit goes through the same lock
and gates.

## Reuse record

- `landing.md`'s steps, `mix gatehouse.handback`, `mix prepush`,
  `Gatehouse.Base` and the review note writer of `coding-loop/FR-043`.
- `Gatehouse.HeavyRun` (`testing/FR-935`).
- `Gatehouse.OpenSpec.TaskLedger` and `Gatehouse.OpenSpec.PersonQueue`
  (the critical archive waits there).
- `Gatehouse.LaneReport` from `start-and-hand-back-a-lane-by-command`.
- Rejected: GitHub merge queues (the work is local; the owner pushes by
  hand); `git rerere` for repeated rebases (hides a conflict the lane
  must see).

## Enforcement

- `coding-loop/FR-155` and `FR-157`: tests in `gatehouse_openspec` over a
  fixture repository with two linked worktrees and a fast
  stand-in for `mix gatehouse.handback` and `mix prepush`, a seam the
  lander takes as its step runner.
- The skill text: a plugin test, and the `prompt_names` step.

## Risks / Trade-offs

- [A long queue] one lander serializes every landing. That is the point;
  the finish gate is the cost a landing pays anyway, and two in parallel
  on one machine were slower than two in a row.
- [A wedged lander] a lander stuck on a step holds the lock. Its
  heartbeat shows the step and time; a person kills it, and the next
  `run` recovers the lock by D2.
- [Archive too early] a lane may tick its last task while another lane
  of the same change still runs. The ledger reads the lane's branch, so
  a change split over lanes archives with its last lane only when the
  other lanes' tasks are ticked on that branch; otherwise it stays open
  and the sweep archives it after.

## Migration Plan

The queue and lock with the steps run by the lander, then the returned
entry's report, then the archive and sweep, then the skill text and
the runner. Landing by hand keeps working while
no lander holds the lock; `landing.md` says to check `mix gatehouse.land
status` first.

## Open Questions

None open. The proposal's Q1 was decided by the orchestrator on 2026-11-06
as the proposal records it, and the tasks follow those
answers.

## Amendment 2026-11-18 (rules and gates review)

### Grounding

Checked on this tree at `56e74905a`:

- The landing command lives in Lagrange's private tree:
  `ops/lib/mix/tasks/lagrange.land.ex` (82 lines) over `Ops.Land`
  (`ops/lib/land.ex`, 323), `Ops.Land.Batch` (`land_batch.ex`, 373),
  `Ops.Land.Plan` (`land_plan.ex`, 181) and `Ops.Land.Queue`
  (`land_queue.ex`, 45, the heavy-run enqueue and wait). The packages'
  only `lagrange.*` task is `lagrange.loop`.
- Packaged landing today: `Gatehouse.OpenSpec.Land` (`mix gatehouse.land`,
  the queue and lander lock of `coding-loop/FR-155`, 362 lines) and
  `Lagrange.Loop.Land` (the runner's rebase and `--no-ff` merge of
  `coding-loop/FR-032`, 257 lines, `queued/5` already on the queue).
- `packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:114`
  runs `mix lagrange.land --batch`: a package depends on a task no
  package defines.
- Shipped skill lines naming the ops task:
  `lagrange-lane-protocol/SKILL.md:79`,
  `lagrange-orchestrator/references/tools.md:105`,
  `lagrange-orchestrator/references/lanes.md:83`,
  `lagrange-reviewer/SKILL.md:38`,
  `lagrange-reviewer/references/landing.md:46`.
- `ops/lib/land.ex:99` runs every landing step with
  `GATEHOUSE_ACTOR=orchestrator`, which `Gatehouse.Actor.parse/1` reads
  as a person today, so the read-only rule only reports the landing's
  merges. The approved D10 of
  `guard-an-agents-writes-from-the-readonly-setting` made the landing
  command "opaque to the guard"; that sentence is removed there.
- `Ops.Land.Batch` calls `Ops.LoopRehearsal.pending/1`
  (`land_batch.ex:318`), a check of Lagrange's own loop files: product
  code inside the landing.
- `coding-loop/FR-249` and `FR-251` name `origin` and `origin/main`;
  Lagrange's base `main` tracks `server/main`, and `origin` is a stale
  mirror.

### D5. One landing module in `lagrange_loop`

`Ops.Land`, `Ops.Land.Plan` and `Ops.Land.Batch` move to
`Lagrange.Loop.Land` (folded with the runner's lander, which keeps
`queued/5`), `Lagrange.Loop.Land.Plan` and `Lagrange.Loop.Land.Batch`,
with `mix lagrange.land` in `lagrange_loop` (`coding-loop/FR-535`).
`Ops.Land.Queue` is deleted: the gate run takes its seat through the
heavy-run admission (`testing/FR-935`), which
`admit-every-gate-run-through-one-seat` makes the one seat.

Where: `lagrange_loop`, not `gatehouse_openspec`, because the batch
code needs the loop's rehearsal and the runner's lander, and
`lagrange_loop` already depends on `gatehouse_openspec`. Alternative: a
`mix gatehouse.land` subcommand (rejected: the task name is in five
skills, two specs and the steward; renaming adds churn and no rule).

Every invocation enqueues its branches on the `Gatehouse.OpenSpec.Land`
queue and lands only while holding its lander lock, so the queue's
lander and the command never merge at once. A batch is one entry.

### D6. A product's steps before the gate are settings

The `land:` section, declared by `Lagrange.Loop.Land` as a
`Gatehouse.Config.Section` in the schema of
`declare-gatehouse-settings-in-one-schema`, has one key now:
`before_gate:`, a list of commands run in order in the landing tree.
Lagrange sets `before_gate: ["mix lagrange.loop rehearse --stale"]`;
the direct `Ops.LoopRehearsal` call goes. A product with no section
runs nothing before its gate.

### D7. The landing merges through the authorship predicate

Before each branch merge, and before each merge of REMOTE/BASE, the
lander calls `Gatehouse.Readonly.authored_by_agent?/3`
(`verification/FR-1310`) for the protected paths the merge would change
(`coding-loop/FR-536`). A yes returns the entry with the path and the
commit; the next entry goes on, as `coding-loop/FR-155/S4` returns a red
one. `Ops.Land.Plan` already refuses a lane that conflicts; a conflict
that still reaches the lander on a protected path stops that entry,
since a resolution there is an agent's edit. The landing sets no
`GATEHOUSE_ACTOR`: it runs as whoever started it
(`verification/FR-1312`), and the `readonly` step in the landing tree
then judges its merges through the same predicate.

### D8. REMOTE is the base's upstream

`Gatehouse.Base.mirror/2` gives REMOTE and BASE
(`coding-loop/FR-249`, `FR-251` modified). A product whose base tracks
`origin/main` sees no change.

### D9. Skills name packaged tasks, checked

A plugin test (`coding-loop/FR-537`) collects every `mix TASK` from
`priv/claude_plugin/skills/**` and from `System.cmd("mix", ...)` and
`["lagrange.*" | _]` command lists in `packages/*/lib`, and fails for a
task no package's `Mix.Task` module defines, naming file, line and task.
`ops/` tasks do not count. The five skill lines name `mix lagrange.land`
and `mix gatehouse.land enqueue`.

### Enforcement (amendment)

- D5: `land_command_test.exs` over a fixture product with no `ops/`;
  the moved `land_*_test.exs` files keep every existing scenario of
  `coding-loop/FR-249` to `FR-359`.
- D6: `land_before_gate_test.exs`.
- D7: `land_authorship_test.exs` over a fixture with a bare `server`
  remote and an agent commit on a contract.
- D9: `skill_commands_test.exs` in `gatehouse_openspec`.

### Forward review (amendment)

#### Related changes

- `guard-an-agents-writes-from-the-readonly-setting`: the predicate;
  depended on.
- `queue-heavy-runs-and-wait-on-them-by-id`: the heavy-run admission; depended on.
- `admit-every-gate-run-through-one-seat`: later folds that admission into
  the one seat; not depended on, since it depends on this change through
  the ladder.
- `land-a-batch-in-one-command`: the plan and batch code; its tasks 5.1
  and 5.2 land first; depended on.
- `know-who-drives-the-loop`: the bound actor the landing runs as; it
  depends on the guard change, not on this one.

#### Options

Two-way door: a module move with a kept task name. Criteria: one
landing code path, a command every product has, no bypass of the
read-only rule.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Move into `lagrange_loop`, keep `mix lagrange.land` (chosen) | a move and a fold | none | a move under an open task | about 900 moved, 100 new |
| Fold into `mix gatehouse.land` subcommands | rename in skills and specs | none | churn in five skills and two specs | about 900 moved, 150 new |
| Keep in `ops/`, ship a shim task | small | every product drifts | the gap stays | about 60 |

Switch if: `gatehouse_openspec` must land without `lagrange_loop` in a
product; then move the module down a package.

#### Load and time budget

One predicate call per merge, a `git log` per protected path; the gate
run is unchanged and still one per batch.

#### Complexity

O(entries x protected paths changed) predicate calls.

#### Resource bounds

The lander lock bounds landing to one process per repository; throwaway
trees are removed as `Ops.Land.Batch` removes them today.

#### Recursion and re-entry

The lander never enqueues; `mix lagrange.land` started while it holds
the lock enqueues and returns the queue position.

#### Failure and degraded mode

A predicate failure returns the entry naming the cause; the queue goes
on. A missing `land:` section runs no step before the gate.

#### Security and tenancy

The landing loses its actor override, closing the read-only bypass.

#### Public interface

`mix lagrange.land` keeps its flags; it moves package. New: the `land:`
section.

#### Observability

Each returned entry names its path and commit in the lane report
(`coding-loop/FR-153`).

#### Second and third step

`record-one-verdict-per-tree` can then read the landing's verdict from
one place.
