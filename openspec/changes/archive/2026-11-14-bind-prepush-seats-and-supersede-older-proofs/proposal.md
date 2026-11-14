## Why

On 2026-11-12 the dev server ran three `lagrange-prepush-*` units at once (`02c9969c`, `b04ec2e7`, `e0e5e1e1`, the last started by `lagrange-green`) with `PREPUSH_SEATS=2` and 16 loop turns; each took over two hours at load 50 on 16 cores. `lagrange-prepush` read the running units and started its own in two steps, so starts that arrived together all saw a free seat, and a unit with no seat file counted as seat 1. Proofs of commits a newer commit on the same branch already replaced kept their seats.

Separately, the background gate (`testing/FR-1033`) clones the checkout's `_build/` into its shadow worktree once and reuses it for good, possibly a copy taken mid-compile, and keeps only the last line of a failed run. 49 intermittent "could not compile dependency :lagrange_engine" verdicts landed since 2026-11-11 while the foreground `mix precommit` was green, with nothing to read behind them.

## What Changes

- **The seat count binds** (`deployment/FR-317`): a start takes a lock, counts every active `lagrange-prepush-*` unit, `lagrange-green`'s included, and a start over the limit is refused naming the running units, as before. `lagrange-green` already waits for a named unit and starts again, so no request is dropped.
- **A newer commit supersedes an older proof** (`deployment/FR-318`): a start of a branch other than `main` cancels the active run of the same branch whose sha is an ancestor of the new sha, exit 130, with `superseded by <short>` in its log. A proof of `main` is never cancelled.
- **The background gate keeps its output and a clean build** (`testing/FR-1207`): every run writes its whole output to `gate.<key>.log` beside the queue files, a failed verdict names it, and a failed run removes the shadow `_build/` so the next run clones the checkout's again.
- **A light command does not queue behind a heavy gate run** (`testing/FR-1208`): on 2026-11-12 `mix openspec.check` of two lanes waited over 30 minutes for the one gate slot behind a landing precommit. `GateSlot` takes `light: true`, giving two slots of their own, and the root `mix.exs` wraps `openspec.check` with it.

## Non-Goals

- A waiting queue of starts inside `lagrange-prepush`; the caller's retry (`lagrange-green`) is the queue.
- Superseding a run on another branch or a proof of `main`.
- A new gate step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-317` and `deployment/FR-318`.
- `testing`: adds `testing/FR-1207` and `testing/FR-1208`.

## Impact

- `packages/lagrange_host`: `files/lagrange-prepush` of the `loop_host` role and `test/loop_host_prepush_test.exs`.
- `packages/gatehouse_openspec`: `priv/claude_plugin/scripts/gate-worker.sh` and `test/claude_plugin/background_gate_test.exs`.
- `packages/gatehouse`: `priv/mix/gate_slot.exs` and `test/gatehouse/gate_slot_test.exs`; the root `mix.exs` and `ops/test/gate_slot_aliases_test.exs` (`testing/FR-1181/S8` now expects `openspec.check` as light).

## Assumptions

- Ids `deployment/FR-317`, `deployment/FR-318`, `testing/FR-1207` and `testing/FR-1208` come from `id_next --peek` and are not reserved; the orchestrator confirms or renumbers them.
