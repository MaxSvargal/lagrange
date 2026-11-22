## Context

See proposal.md, Why. `Lagrange.Loop.Store.TaskRun` moves through
`ash_state_machine`: `waiting` returns to `running` only on an answer,
`stalled` is final, and `:fault` (`running` or `waiting` to `failed`) is
the only other way out of `waiting`. `Lagrange.Loop.Inbox.withdraw/2`
(`coding-loop/FR-248`) uses that `:fault` with the ask `withdrawn: ...`.
`Lagrange.Loop.Gc` and the approved `coding-loop/FR-352`,
`coding-loop/FR-353` and `coding-loop/FR-374` keep every loop and worktree
with a `waiting` or `stalled` run, whatever its age. So a parked run that
nobody answers is kept forever, and its loop's worktree with it.

`Lagrange.Loop.Decide.decide/4` records the decision under the item's lock
and then runs the effect outside the transaction; a failed effect clears
the decision, a killed one cannot. `Lagrange.Loop.Reap` (`coding-loop/FR-381`)
later parks the run again but leaves the decision, so the next identical
answer is `{:ok, :already_applied}`.

`Lagrange.Loop.Worktree.restore/2` cherry-picks a kept ref with
`--no-commit` and resets the index, leaving the diff uncommitted on
purpose for the answer's turn. `park_kept` in `Lagrange.Loop.Runner`
keeps it again on a park; a run that ends any other way leaves it, and
the loop's next answer in the same worktree fails at its restore or base
merge.

## Goals / Non-Goals

**Goals:** every parked run has an end that a command, a rule or age
reaches; the end keeps the work; no decision or diff is left that blocks
the next answer.

**Non-Goals:** the delivery path of `hand-an-answer-back-to-the-watch`;
gc's removal rules (`free-finished-loops-and-report-gc-truthfully`).

## Decisions

### D1. A `withdrawn` state, not `:fault`

`TaskRun` gains the state `withdrawn` and the transition `:withdraw` from
`waiting` and `stalled`. `failed` means a harness fault in `status`,
`metrics` and the orphan rules; a withdrawal is not one, and a stalled run
could not take `:fault` at all. `Inbox.withdraw/2` and
`Inbox.withdraw_group/3` move to `:withdraw`; the rows already `failed`
with a `withdrawn:` ask are left, since every reader already keys on the
ask's prefix (`Lagrange.Loop.Store.Announce`). Alternative: a `:fault`
from `stalled` too. Rejected: it counts every withdrawal as a fault and
keeps the meaning in a string.

Because `withdrawn` is neither `waiting` nor `stalled`, the parked rules of
`coding-loop/FR-352`, `coding-loop/FR-353` and `coding-loop/FR-374` stop
keeping a withdrawn run's loop with no edit to their text.

### D2. Closed tasks and gone changes beside the picker's skip

`coding-loop/FR-504` runs where `Inbox.withdraw/2` already runs (watch
tick, `status`, `inbox`), reading the same base tree, so no new pass or
schedule. A ticked task and an open task marked `{operator: ...}` are
read with `Lagrange.Loop.Tasks` (the operator reason is SCR-001: the
picker drops such a task before its skip list, so `coding-loop/FR-248`
never withdraws its run); a gone change
is a missing `openspec/changes/<change>` in the base tree, and the reason
says `archived` when `openspec/changes/archive/*-<change>` exists.

### D3. Expiry at 3 days, and one restart

The default `parked_ttl_days: 3` equals `worktree_ttl_days` of
`coding-loop/FR-353`, so a parked run and an idle worktree age on one
clock. On 2026-11-16 the oldest parked run was 5 days old, so 3 days
withdraws the backlog. Nothing is lost: the kept ref and branch stay and
the task stays open. Without a restart, an expired run's change would
never be started again (the watch starts a change with a non-orphaned
loop only by hand, `coding-loop/FR-015`), so expiry would turn a visible
ask into a silent hold. The restart is once per change, task and ask
shape, using `coding-loop/FR-313`'s fold key; a second expiry asks the
person through the alert path of `coding-loop/FR-478`. Alternative:
escalate instead of withdrawing. Rejected: the 233 piled up while asks
were open and visible; another item adds no answer.

Stalled runs take the same clock. `coding-loop/FR-476` retries a stalled
change when its base moves; that retry's park or convergence supersedes
the stalled run by D4, and an untouched one expires.

### D4. One parked run per task, in the store

An Ash identity `one_parked_run_per_task` on `[:repo_root, :change, :task]`
with `where: expr(state in [:waiting, :stalled])` (a partial unique
index) makes a second parked run a refused write rather than a convention.
`:park` and `:stall` run a change that first withdraws the older parked
run of the task in the same transaction, then transitions. `:converge`
withdraws them after it. `coding-loop/FR-363` already stops a new session
on a parked task; the 3 duplicates came from runs that started before it
or raced it, which the identity closes. The first tick's cleanup is a
read grouped by change and task, newest kept.

### D5. A reaped run's decision

`Reap` knows the effect's process is gone. Before
`hand-an-answer-back-to-the-watch` lands, it calls `Decide.undecide/2`
and reopens the ask; once the watch delivers decisions
(`coding-loop/FR-462`), the decision stays and the watch's delivery count
bounds it. Either way the rule of `coding-loop/FR-507` holds: nothing
waits on a decision no one delivers. `undecide` is the CLI face of the
existing `Decide.undecide/2`, with the liveness test of `Reap` (pid, start
time, host) for its refusal.

### D6. The attic for a run's leftovers

The attic ref follows `coding-loop/FR-353` (`refs/loop-attic/<branch>`),
with the run's 8-character id appended so several runs of one loop do not
overwrite each other. The write reuses `Worktree.keep/2`'s snapshot (a
`commit-tree` over the worktree with untracked files, then reset and
clean). It runs in the runner's end path for every outcome but `converged`
and a kept park, and as a check at the start of an answer, a delivery, a
base merge and a turn, which covers a process killed before its end path.
`coding-loop/FR-494` (untracked files a ref would add) runs after it and
is unchanged.

### D7. The build lock

Not yet proven which process held the lock in the 7 minutes. Hypothesis
H1: a `mix lagrange.loop` command holds the checkout's build lock through
its own compile and then waits on a child `mix` in the same checkout,
which waits on that lock; every later command then waits too. Task 3.1
captures the process tree and the lock holder before any fix. The fix
follows the evidence: run the store-only commands with the build check
skipped when the build is current, reusing the private build path of
`coding-loop/FR-450` for a command that finds the lock held, and never run
a child `mix` in the caller's own checkout while holding it. The holder
report reads the lock's owner the way Mix records it.

Finding of task 3.1, MEASURED 2026-11-21 (`docs/agents/measurements.md`):
H1 did not hold. Mix 1.20 records the lock under
`$TMPDIR/mix_lock_user<uid>/<md5 of the build path>/lock_<n>`, each file a
switch byte and two copies of the owner's TCP port and OS pid; `port 0`
reads free. With `status`, `inbox` and `log` started at once on a current
build, the holder was always a sibling command's own beam in Mix's
start-up check: `deps.loadpaths` takes the lock for every path dependency
and `compile.all` on every run, before any code of the task. The lock read
free while a command body ran, and no command starts a child `mix` in the
caller's checkout. The 9 minutes of `status` (1.6 s CPU) were
`Lagrange.Loop.Claims.read/1`: one `git fetch` over SSH per claim, 144 in
a row. The fix: read the claims with one `ls-remote`, one fetch and one
`git cat-file --batch`, and the holder report around the command's own
compile; S1's wording goes to SCR-002, since the start-up wait comes
before the platform's code.

## Enforcement

- The state machine and the identity enforce D1 and D4 in the store; a
  write past them fails.
- The scenarios of `coding-loop/FR-503` to `coding-loop/FR-509` are the
  oracles, listed in `contract.yaml`.

## Reuse record

- `Lagrange.Loop.Inbox.withdraw/2` and `withdrawn/3`: the event and ask
  shape, reused; only the transition changes.
- `Lagrange.Loop.Decide.undecide/2`: reused as is for the command and D5.
- `Lagrange.Loop.Reap`: its process test is the liveness for `undecide`
  and for D6's "no live run".
- `Lagrange.Loop.Worktree.keep/2`: its snapshot is the attic write.
- `coding-loop/FR-313` fold key (the private `group_key/1` of
  `Lagrange.Loop.Inbox`, change, task and `Spend.shape/1` of the ask): the
  ask shape for D3 and D4, made public for the watch.
- `coding-loop/FR-478` alert path (`Inbox.alert/3`): the person item of a
  second expiry.
- `coding-loop/FR-396` `change:CHANGE` hold: `--hold`.
- `coding-loop/FR-450` private build path: D7, once it lands; considered
  and not adopted alone, since it covers declared gate commands only.
- `mix gatehouse.heavy` queue: considered for D7 and rejected; it orders
  heavy gate runs, not short store reads.

## Risks / Trade-offs

- [A person was about to answer an expired ask] → the task restarts once
  from the same branch with the same kept ref and asks again if the cause
  holds; `parked_ttl_days` is per host and `0` turns expiry off.
- [The identity's migration fails on the duplicates already stored] → the
  migration runs the first-tick cleanup of `coding-loop/FR-506` before it
  creates the index.
- [D7's hypothesis is wrong] → task 3.1 measures first, and the
  requirement is stated by its outcome, not by the mechanism.

## Migration Plan

One migration: the partial unique index, after withdrawing duplicates. No
backfill of `failed` rows. Rollback: drop the index; `withdrawn` rows read
as ended under the old code's catch-all.

## Evidence

MEASURED 2026-11-16, triage of the loop host's parked runs
(`~/loops/logs/parked-triage-2026-11-16.tsv` on dev1): 233 parked runs,
the oldest from 2026-11-11; 9 ended through `:fault` under `mix run`; 43
stalled (26 "the turn moved no line", 17 "one finding failed three
times"); 3 duplicate parked runs of one change and task; 6 loops whose
other runs failed with "local changes would be overwritten"; 4 runs with
a decision set and the run waiting; several `mix lagrange.loop` commands
at 0 CPU for 7 minutes on the build lock.
