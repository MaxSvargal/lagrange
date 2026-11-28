## Why

`state-the-public-surface` reported on 2026-11-05 that a signal can be
lost without the caller knowing, and that the upgrade moving products
onto the signal facade says nothing about the new answer. Both still
hold on `main`:

- **A signal to a run that ends at the same moment is dropped, and the
  caller hears `:ok`.** `Lagrange.Engine.Port.AgentRuns.signal/4` reads
  the run and checks that it is not terminal outside any lock
  (`packages/lagrange_engine/lib/lagrange/engine/port/agent_runs.ex:237-250`).
  It then calls `Lagrange.Engine.signal/4`, which takes the run's lock.
  When the run is over by then, it answers `{:ok, :over}`, and that
  answer becomes `:ok`
  (`packages/lagrange_engine/lib/lagrange/engine/flow/signals.ex:37-65`).
  A person's answer to a waiting run can vanish, while the screen says
  it was sent.
- **The upgrade retargets calls and keeps quiet about the new answer.**
  Upgrade step `2917ace1` rewrites `Lagrange.Engine.signal` calls to
  `Port.AgentRuns.signal`
  (`packages/lagrange_kernel/lib/mix/tasks/lagrange_kernel.upgrade.ex:82`).
  The facade refuses a finished run with
  `{:error, %Refused{reason: :run_finished}}`. Axonn logs every
  `{:error, _}` from that call as a warning
  (`axonn: apps/axonn/lib/axonn/design/request.ex:190-199`). After the
  upgrade, signalling a finished run, a normal event, becomes a warning
  nobody acts on. Nothing told the product's owner about it. Axonn's
  `AxonnWeb.Api.Refusal` also implements its JSON error for the
  internal `Lagrange.Engine.Run.Request.Refused`
  (`axonn: apps/axonn_web/lib/axonn_web/api/refusal.ex`), not the
  facade's public `Port.AgentRuns.Refused`.
- **The rename helper works around Igniter.** Igniter 0.8.5's
  `rename_function` does nothing after an include-all, so
  `Lagrange.Product.Upgrade.rename_call/3` exists
  (`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:48`).
  Nothing tells us when Igniter fixes it, so the copy would outlive its
  reason.

This change comes after `state-the-public-surface`, which owns the
facade and the tiers it refuses with.

## What Changes

- **The facade decides "finished" under the run's lock.** A signal the
  engine finds over answers `{:error, %Refused{reason: :run_finished}}`.
  A signal answers `:ok` only when it was written.
- **An upgrade that retargets a call names each call site and the
  answers it now gets.** The notice lists file and line and the new
  refusals, so the owner handles `:run_finished` on purpose.
- **A test pins Igniter's defect.** It fails when Igniter's
  `rename_function` starts working, and its message says to drop
  `rename_call/3`. A person reports the defect upstream.

## Non-Goals

- Editing Axonn. The product edit is the owner's (attended task 2.2).
- Resetting Axonn's internal-reference ceiling. That is
  `state-the-public-surface` task 4.2.
- Retrying a signal for a finished run. A finished run takes no input.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-572`.
- `platform`: adds `platform/FR-141`.

## Impact

- `packages/lagrange_engine`: `Port.AgentRuns.signal/4` and
  `Flow.Signals.deliver/3`.
- `packages/lagrange_kernel`: `Upgrade.rename_call/3` reports the call
  sites, and a characterization test covers Igniter's `rename_function`.

## Consumers

- axonn: signalling a finished run now answers `:run_finished` even in
  the race. `request.ex` should treat that as normal, and
  `AxonnWeb.Api.Refusal` should name the public struct. Cost: two small
  edits by the owner. Escape hatch: none needed; the answer only
  becomes truthful.
- Reelsberry, RESHER: no call site today. Cost: none.
