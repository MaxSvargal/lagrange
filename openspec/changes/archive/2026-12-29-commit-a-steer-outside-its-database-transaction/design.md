## Context

`coding-loop/FR-207` versions each steerable subject with a `rev` and
applies a command only at the `rev` it read. Its implementation runs the
effect "in the same transaction, only for the winner"
(`openspec/changes/hand-the-orchestrator-to-a-fresh-session/tasks.md`,
task 4.1). That was safe while the effect was quick. `coding-loop/FR-055`
makes the priority effect a commit through the product's hooks, and
`testing/FR-1344` turns that commit into a full precommit for the
orchestrator, so the effect now takes minutes and outlasts the connection.

## Evidence

MEASURED 2026-11-23, read only on 130.17.17.61 as `dev2`, using
`sudo -n /usr/local/bin/lagrange-as dev1` and `psql -d lagrange_loop_dev1`:

- `/tmp/rs-asks/prio-hand-an-answer-back-to-the-watch.out` (13:24:41) and
  `/tmp/rs-asks/prio-pass-every-repository-the-steward-policy-names.out`
  (13:26:17), the second attempts, both with `--rev 31`:
  `Postgrex.Protocol ... disconnected: ** (DBConnection.ConnectionError)
  client #PID<0.94.0> (:erlang) timed out because it queued and checked out
  the connection for longer than 15000ms`, at `System.do_cmd/3` <-
  `Lagrange.Loop.Git.run/3` (`packages/lagrange_loop/lib/lagrange/loop/git.ex:19`) <- `Lagrange.Loop.Priority.set/4`
  (`packages/lagrange_loop/lib/lagrange/loop/priority.ex:43`) <- `Lagrange.Loop.Steer.apply_at/6` (`packages/lagrange_loop/lib/lagrange/loop/steer.ex:185`)
  <- `Ash.DataLayer.transaction/5` <- `Lagrange.Loop.Repo` transaction. Then
  `** (Mix) the commit was refused: ... precommit: passed on tree
  957f035a6e0a / HEAD detached from 26df0760c / nothing to commit, working
  tree clean`, `EXIT 1 try 1`.
- The dev1 user journal: unit
  `orch-prio-hand-an-answer-back-to-the-watch-1123b` ran 12:51:05 to
  12:54:48 and `orch-prio-pass-every-repository-the-steward-policy-names-1123b`
  ran 12:54:48 to 13:00:45. These were the first attempts, which ended in
  `:rollback`, as reported by the orchestrator. Their output files were
  overwritten by the second attempts, which ran 13:22:46 to 13:26:17.
- `/home/dev1/loops/lagrange` reflog: `bdbe73447` at 12:51:30 and
  `684f94c08` at 12:55:18, each `Set the priority of ... to 1` with
  `Priority-Set-By: orchestrator`, on `HEAD detached from 26df0760c`. The
  reflog also shows `checkout: moving from daa19391e... to 26df0760c...` at
  2026-11-23 11:50:45, which left the 14 priority commits of 2026-11-22
  (10:06:00 to 19:08:56) behind.
- `git for-each-ref --contains 684f94c08` prints nothing: no branch holds
  either commit. Local `main` = `origin/main` = `817a12ac7`, and `26df0760c`
  is an ancestor of it.
- `origin/main`: the `.openspec.yaml` of
  `hand-an-answer-back-to-the-watch` and of
  `pass-every-repository-the-steward-policy-names` have no `priority:` line.
  Of the 14 changes in the commits of 2026-11-22, 13 are still open and none
  has `priority: 1` on `origin/main`. For example,
  `drive-a-loop-from-a-chat-within-limits` has `priority: 7`, and
  `schedule-gate-work-by-measured-cost` has none.
- `subjects` row (`/home/dev1/loops/lagrange`, `priority`): `rev 31`,
  `person dev1`, `updated_at 2026-11-22 07:33:40` UTC (10:33:40 MSK, the
  commit `a13dd0e51` for `skip-a-precommit-the-tree-already-passed`). Its
  value lists `refresh-a-queued-prepush-on-a-moved-main 1` and
  `skip-a-precommit-the-tree-already-passed 1`, which `origin/main` does not
  carry, and it lacks both of today's changes. No `steer%` events since
  2026-11-23.
- `/tmp/rs-asks/lg-brief-1123.out`: `rev: limits 11, priority 31`.

## Goals / Non-Goals

Goals: no connection is held across an effect; a failure leaves the base
and the row consistent or repairable on the next call; a repeat settles; an
applied priority reaches the base the watch reads. Non-goals: the hook's
length and the served command (see the proposal).

## Decisions

### D1. Read, effect, record (`coding-loop/FR-799`)

`apply_at/6` becomes three steps. First it reads the row (a person without
`--rev` takes the current `rev`). Then it runs the effect with no checkout
held. Last, it runs one statement, `update ... where rev = read`, outside
`Ash.transact`. Two orchestrator steers that race both reach the effect.
Git serialises their commits on the base: the publish of D4 uses a lease,
and only one of the two record updates succeeds. The loser undoes its
unpublished commit, or with D4's order never publishes it, and is refused as
`stale` as today.

Alternative 1: claim the `rev` first (rev to rev+1 with a pending marker),
then run the effect, then clear the marker. Rejected: a crash between the
steps leaves a claimed `rev` with no commit, which needs its own expiry.
Alternative 2: raise the repo `timeout`. Rejected: it still holds a
connection, and the pool is small (`coding-loop/FR-387`), for minutes.

### D2. Order: commit, record, publish (`coding-loop/FR-800`, `coding-loop/FR-802`)

The commit is made in a temporary worktree of the base tip and is not yet
on any ref. If the record update is stale or errors, the worktree is
removed and nothing is left behind. If it succeeds, the commit is pushed
with `--force-with-lease=refs/heads/<base>:<tip>` and the local base is
moved (`update-ref <base> sha tip`). If the push is refused, the row
already names a value that the base lacks. The command fails, naming the
refusal, and D3 repairs the row on the next call.

### D3. Reconcile from the base (`coding-loop/FR-800`)

Before it reads `rev`, a priority steer computes `Steer.order/2` over the
base's view (not the checkout's working tree). When that order differs from
the row's value, it records the base's order at `rev + 1` with a
`steer_reconciled` event (old value, new value, base commit). Only then does
it compare the command's `rev`. The `rev` the command carries is then one
behind, so the command is refused as `stale` with the current `rev`. That is
the honest answer: the subject moved. The base's file is the truth because
the watch reads it.

### D4. The base, not HEAD (`coding-loop/FR-802`)

`Priority.set/4` takes the base from `Gatehouse.Base.ref/1`, as the watch
does. It never commits on the checkout's `HEAD`, so a detached or moved
checkout cannot strand a priority.

### D5. Same bytes, no commit (`coding-loop/FR-801`)

If the base's file already carries the value (after `Metadata.put/3`, or
with the line absent for `none`), `Priority.set/4` returns
`{:ok, :unchanged}` without running git. The steer answers
`:already_applied` (after D3 has reconciled the row). The hooks do not run.

## Risks / Trade-offs

- A push per priority: one round trip to `/srv/git/lagrange.git`, plus the
  server's hooks on `main`, if any. This is also what a person's priority
  commit costs today.
- Between commit and record, another process can read the row's old value.
  This does no harm, because the watch reads the base, and the base moves
  only after the record.
