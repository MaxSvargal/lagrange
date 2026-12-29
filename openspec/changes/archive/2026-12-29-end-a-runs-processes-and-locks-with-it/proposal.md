## Why

The systemic review of 2026-12-19 (`~/manual/review-1219/slots-env.md`, defects D3, D4, D5, D9 and D10; incident classes 11 and 12) found five ways a loop run leaves a process or a lock behind it, or lets two owners hold one slot, lock or claim:

- A task-gate scope (`lagrange-task-gate-<run>-<sha12>`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex`) is a unit of its own, outside the run unit's cgroup, and only the run BEAM's `halt/1` (`packages/lagrange_loop/lib/lagrange/loop/task_gate.ex:279`) stops it. A run unit stopped, restarted or OOM-killed leaves the scope running in `.gate-<slot>`, and the retry reuses the scope's name, so `systemd-run` refuses it.
- `Slot.switch/4` (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:323`) stops the processes left in a slot by their working directory. A pool user's process has a cwd this account cannot read and a pid it cannot signal, and a process writing into the slot from elsewhere has no cwd there.
- `Warm.take_lock/1` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:812`) steals a stale lock by reading its pid and renaming the file. Two stealers that read the same dead pid both end up holding it; `kill -0` reads another account's live pid as dead and a reused pid as alive; a lock an Erlang process took stays held when that process is killed, since the BEAM it names lives.
- `Claims.claim_all/4` (`packages/lagrange_loop/lib/lagrange/loop/claims.ex:293`) checks lock overlap against one read of the live claims, then pushes one ref per change: two claimants of overlapping locks both pass.
- `Claims` and `IdClaims.info/4` fetch into the shared root and read `FETCH_HEAD`, which any other fetch there overwrites in between.

## What Changes

- A scope `Gate` starts is bound to the caller's own user unit (`BindsTo=`, `After=`), so stopping or killing the run unit stops the scope and everything in it; each task-gate attempt gets a scope name of its own.
- `Slot.switch/4` records the cgroup of the run unit that switched the slot, and the next switch kills every process of that cgroup, of any account, through `cgroup.kill`, before it resets the slot.
- `Warm.take_lock/1` is a `flock(1)` held by a port the taking Erlang process owns: the kernel ends it with the process or the OS process, whoever's pid the file names.
- `Claims.claim_all/4` reads the live claims again after its push and drops, refused, a change it did not hold before whose locks overlap a claim taken meanwhile.
- `IdClaims.fetched/3` fetches a ref into a ref of the call's own and removes it after; no claims code reads or writes `FETCH_HEAD`.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `coding-loop`: four added requirements, below.

## Non-Goals

- A deadline and a process group for every spawn (review F1), the env allowlist (F2, F11), the agent CLI's process group (F5), trainq's `KillMode` (F6) and worktree admin serialization (F9).
- An unscoped gate's OS child when `halt/1` kills its Erlang process: the run unit's cgroup still ends it with the unit.

## Metric

`orphan_task_gate_scopes_per_day`: `lagrange-task-gate-*` scopes on 178 whose run unit is gone, sampled by the health pass; target 0.

## Impact

- `packages/lagrange_loop`: `gate.ex`, `runner.ex`, `slot.ex`, `warm.ex`, `claims.ex`, tests `unit_reap_test.exs`, `warm_lock_test.exs`, `claims_race_test.exs`, `warm_seed_test.exs`, `config/config.exs` (the `:systemd` tier).
- `packages/gatehouse_openspec`: `id_claims.ex`, `change_claim.ex`.
- `ops/tiers.exs` and `docs/agents/testing.md`: the `:systemd` tier.
