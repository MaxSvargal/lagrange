## Context

Evidence comes from Axonn's production host on 2026-11-19 and is cited in the proposal. Each decision below names its enforcement.

## Decisions

- **D1. Detached start.** `start_child` with `detached: true` calls `Engine.admit_flow_run!` with `parent_run_id` and `parent_policy` as today, records the child's id on the parent's step, and returns `:continue`. It does not call `wait_run!`. The step named by `joins_at` reads the child with `Engine.run_outcome/1`. A child that has finished gives its outcome. A child still running is cancelled through the existing cancel path, and the join reads the last result the child recorded (`child_result` event), or `:none`. Enforcement: the flow DSL's verifier refuses a `joins_at` that names no later step, and it refuses `forwards:` on a step that is not detached.
- **D2. Forwarded signals.** The parent's signal handler checks the detached children of its run. Each signal named in a child's `forwards:` is delivered again to the child through `Engine.signal/3`. The child's handler sees the signal as its own. No new transport is added.
- **D3. Children never fail parents.** A detached child's failure is recorded as `child_failed` on the parent and goes no further. Only the join reads it.
- **D4. Deployment wait.** `Interface` already answers `{:sandbox_unavailable, :no_capacity}`. The build phase maps exactly that answer to the `awaiting_capacity` phase and enqueues `AwaitCapacity` with the deployment's id. Each retry checks `Placements.admit/3` with `wait_ms: 0`. The deadline is `:deploy_capacity_wait_ms` (30 minutes). The phase transitions are the existing table in `Deployment.Phases`, which refuses any move not declared (`sandbox/FR-238`). Any other `sandbox_unavailable` reason fails as today.
- **D5. Browser reservation.** `Reservation.amount_mb/1` already computes the p95 of 7 days ×1.25, with a floor and the cap. The cap rule for a sandbox with no environment is removed, so a browser with readings reserves its measured amount. Readings come from the same placement samples. Enforcement: `gateway_admission_test.exs` gains a browser with readings.
- **D6. `start_withdrawn`.** A periodic sweep beside `Placements.release_dead/0` lists records that have been `starting` longer than `:start_withdraw_after_ms` (15 minutes). It withdraws each one whose `last_request_at` is older than the bound, or that has no Oban job in `available`, `scheduled`, `executing` or `retryable`: in one transaction it sets the record `stopped` with `start_withdrawn` and cancels its `AwaitCapacity` job. A waiting start holds no placement, so nothing is released. The sweep is idempotent.

## Reuse record (Principle XI)

| Need | Candidates looked at | Taken |
|---|---|---|
| detached child | `Flow.Runner.start_child`; `Engine.admit_flow_run!`; Oban job | `admit_flow_run!` without `wait_run!` |
| forward signals | `Engine.signal/3`; PubSub | `Engine.signal/3` |
| deploy wait | `Workers.AwaitCapacity` (sandbox starts), `Deployment.Phases` | both, with a new phase |
| p95 reservation | `Reservation.amount_mb/1` | as is, with the cap rule removed |
| stale queued starts | `Placements.release_dead/0`, `BootRecovery`, `AwaitCapacity` | a sweep beside `release_dead/0` that cancels the wait |
