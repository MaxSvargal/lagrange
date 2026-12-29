## Why

The owner (2026-12-14): every hand unstick becomes a platform class with a test; the loop never waits on a person for a machine fault.

An orchestrator triage of 45 waiting runs of one product on host 178 on 2026-12-18 found four classes the orchestrator had to unstick by hand, and could not (design.md, Evidence):

- Runs 63d6a7cc, 07ed68de and a2b53b4f met EPERM ("not owner") on files under a slot's `deps/`, and 17d4c800 a seat template failure. Their blocked asks reached the person: the `needs_person` class of `packages/lagrange_loop/lib/lagrange/loop/settle.ex:42` matches "owner", and the orchestrator's `answer` was refused as "addressed to the person" (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:328`).
- The runner's deps sync (`packages/lagrange_loop/lib/lagrange/loop/slot_deps.ex:64`) writes `deps/` as the runner's account and never shares it with the pool group, so the coder's account cannot write it.
- Five orphan alerts (`harness:CHANGE:TASK:orphaned`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:3553`) stayed open after their runs were withdrawn, converged or ticked on main.
- Limit asks of one product stayed after the limit ended: once their item is escalated to the person, the settle pass skips them (`packages/lagrange_loop/lib/lagrange/loop/settle.ex:83`), so the probe's retry never reaches them.

## What Changes

- **`coding-loop/FR-10195`: a machine fault (EPERM, ENOSPC, a missing tool, a seat template failure) named in an ask is retried on a fresh slot up to `Blocked.env_limit/0` times, then alerted to the orchestrator; it never asks the person.**
- **`coding-loop/FR-10196`: what the runner's deps sync writes into a pooled slot is shared with the pool group.**
- **`coding-loop/FR-10197`: an ask that waits on the machine (a limit refusal or a machine fault) stays the runner's and the orchestrator's, even once escalated to the person.**
- **`coding-loop/FR-10198`: an orphan alert closes once its run no longer waits on its orphan ask.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10195, coding-loop/FR-10196, coding-loop/FR-10197, coding-loop/FR-10198 (added).

## Non-Goals

- Per-account `deps/` roots: `deps/` stays the pool's one tree (`coding-loop/FR-1979`); the coder's builds already go to `_build/as-USER`.
- Redelivering the four refused runs by hand: once this lands, the settle pass retries them itself.

## Metric

- Hand unsticks of machine faults on 178: 4 runs and 5 alerts on 2026-12-18; target 0.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/blocked.ex`, `settle.ex`, `decide.ex`, `slot_deps.ex`, `reap.ex`, `watch.ex`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/settle_test.exs`, `packages/lagrange_loop/test/lagrange/loop/watch_orphan_resume_test.exs`, `packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs`.
