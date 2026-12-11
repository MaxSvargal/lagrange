## Why

On 2026-12-11, on the owner's Mac (load average 150 to 230), lane lgratchet-1211 lost about 40 minutes to one leftover process. A lane commit (`mix gatehouse.openspec.task_commit`, run under `timeout 590`) was killed at 03:04 +07 while its `pre-commit` hook was running the `readonly` guard of `testing/FR-2064`. The kill reached the outer command only.

The hook's `sh` (pid 9925) kept running, and so did its `mix gatehouse.step readonly` (pid 53211). That step had re-run itself in the gate environment through `Gatehouse.Gates.in_gate_env/4` (`packages/gatehouse/lib/gatehouse/gates.ex:2010-2025`), as a nested `mix gatehouse.step readonly` (pid 26888). The parent then sat at 0.0% CPU for 24 minutes.

Every later `task_commit` in that worktree printed `Waiting for lock on the build directory (held by process 53211)`, compiled `visitor_sign_in`, and then made no progress. That happened three times between 02:58 and 03:24. Its own nested step (pid 73634) stayed at 0.0% CPU. Once 53211 and its tree were killed by hand at 03:24, the waiting step went to 10.7% CPU within a minute, and the commit landed at 03:41 as 35881c21a1.

Nothing ended the wait and nothing named the holder. The wait printed nothing for more than 20 minutes, and the agent found the holder only by walking `pgrep -P` trees and `lsof -d cwd`.

At 03:24 the same Mac held long-running `pre-commit` hooks in other worktrees. Lane hooks were 54 minutes old in lagrange-wt/lgbrief-1211 and 60 minutes old in lagrange-wt/lgbare-1211. RESHER worktrees held two hooks each: 12 and 13 minutes in p14-1210b, 4 and 10 minutes in kit-1211. Whether each of those waited on a build lock was not checked. This change makes the next one say so itself.

What the specs hold today:

- `testing/FR-1344` (an actor's commit is the gate) and `testing/FR-2064` (a lane commit runs only the guards, open change `gate-a-lane-once-at-hand-back`) say which steps the hook runs. They say nothing about how long a step may wait, or what happens to a step whose commit is gone.
- `testing/FR-1344` already has the refusal this needs: an `environment` end refuses the commit with exit 75 and names the cause.
- `coding-loop/FR-450` gives a declared read-only command a private build when the lock is held. It covers loop gate commands (`packages/lagrange_loop/lib/lagrange/loop/private_build.ex`), not the hook's guards.
- `testing/FR-1067` puts a session hook's background work in its own process group so a hang-up does not stop it. It is the opposite case: there the work should outlive its parent, here it must not.
- `testing/FR-1355` names who sent a signal to a heavy run. Nothing names the holder of a build lock.

The gap: a step the commit hook starts may outlive its commit, and it may hold the build lock while it does. A step that finds the lock held waits with no bound and without naming the holder.

## What Changes

The practice is to fail closed with a bounded lock wait and name the holder in the refusal. The process that took a resource is tied to the life of its requester, so a leftover holder is the exception and the refusal says how to clear it.

- **The hook's steps end with their commit (`testing/FR-2141`).** The `pre-commit` hook runs each step in a process group of its own and watches the git process that ran it. When that process is gone, or the hook gets `SIGHUP`, `SIGINT` or `SIGTERM`, the hook ends the group within 5 seconds and exits non-zero.
- **The build lock wait is bounded and names its holder (`testing/FR-2142`).** A step the hook runs that has printed Mix's `Waiting for lock on the build directory (held by process P)` line, and nothing after it, for `GATEHOUSE_LOCK_WAIT_S` seconds (default 300) is ended. The hook then refuses the commit with exit 75, as an `environment` end of `testing/FR-1344`. The refusal names P, its command line, its age, its working directory and whether its parent is alive. When the parent is gone, it adds the line `kill <P>` as the fix. The hook never kills a holder it did not start.
- **A step re-run in the gate environment holds no lock while its child runs (`testing/FR-2143`).** `Gatehouse.Gates.in_gate_env/4` runs the child only after the parent has released every build lock it took, so a second command in the parent's environment never waits on an idle parent.

## Non-Goals

- `coding-loop/FR-450` private builds for the hook's guards. Copying `_build/` per guard at this load costs more than the wait it saves. A later change may declare the guards read-only once these bounds are measured.
- Killing another session's process. The refusal names a leftover holder and its fix. A person or the orchestrator runs that fix.
- The full precommit run (`gatehouse.run precommit`) and `GateSlot` admission (`testing/FR-1181`, `testing/FR-1317`): unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `testing/FR-2141`, `testing/FR-2142` and `testing/FR-2143` (added), beside `testing/FR-1344`.

## Metric

- Minutes a lane commit's hook spends waiting on a build lock it did not take. On 2026-12-11 in lgratchet-1211 it was about 40 minutes over three attempts. Target: at most `GATEHOUSE_LOCK_WAIT_S` (5 minutes) per attempt, and an attempt that is refused names the holder.
- `pre-commit` processes in a lane worktree whose git process is gone. On 2026-12-11 one lived 26 minutes. Target: none older than 5 seconds.

## Impact

- `gatehouse`: `priv/githooks/pre-commit`, `priv/githooks/fix-line` (a `pre_commit.build_lock` fix), and `lib/gatehouse/gates.ex` (`in_gate_env/4`).
- Tests: `packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs` and a new `packages/gatehouse/test/gatehouse/gates_gate_env_lock_test.exs`.
