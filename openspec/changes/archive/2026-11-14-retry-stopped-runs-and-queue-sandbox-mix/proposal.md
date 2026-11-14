## Why

Axonn's VetinOS BUG-065 and BUG-067 (board `axonn/slava-ux-mvp`). The
production journal for run `01a1a2de-90d5-7d9f-b22b-2241ac7b5709`
(2026-11-04) shows a catalog install's `mix deps.compile` and the coder's
`mix ash.codegen initial` running in one sandbox at once, racing for the
build-directory lock. The coder then stopped with `:continuations_exhausted`,
and the person could only start a new build, losing the plan and the stages
already finished. The owner asked for a "Retry build" action that keeps
the plan. BUG-067: a fork refused with no logged reason; the fork's fallback
to a history fork, when the product cannot carry the open question, had no
test.

## What Changes

- `Lagrange.Hosting.Script.in_turn/3` runs the mix commands of one sandbox
  record one at a time, under a per-record `:global` lock that a nested call
  in the same process re-enters. `Script.run/3` sends every command through
  it. Commands that are not mix, and other sandboxes, do not wait
  (`sandbox/FR-312`).
- `Lagrange.Engine.retry_run/2` retries a run that stopped: a successor in
  the same thread, started at the stage the run stopped in, holding a
  finished copy of every stage the run finished, with their artifacts and the
  run's own, and the product's rows linked through the lifecycle's
  `on_fork/3`. The stopped run keeps its record. Only a `:failed` run that is
  still its thread's latest is retried, under a row lock (`engine/FR-606`).
  `Successor.admit/4` becomes callable by it.
- A test holds `Fork.fork/2`'s fallback: when `on_fork/3` refuses, the fork
  is a history fork with no run, and the reason is logged (`agents/FR-547`).

## Non-Goals

- Queueing `MaterializedApp.start/restart`, which call
  `execute_in_sandbox` directly; they start the app and do not compile.
- Backing off between a stage's continuations, or stopping them while the
  product's app is down. The engine has no app-down signal yet.
- Carrying the stopped stage's own plan or progress events into the retry.
  The retried stage plans again.
- Copying gates. A retried run starts past them.

## Impact

- `packages/lagrange_hosting/lib/lagrange/hosting/script.ex`
- `packages/lagrange_engine/lib/lagrange/engine/retry.ex` (new),
  `engine.ex`, `successor.ex`
- `packages/lagrange_engine/test/support/fixtures/echo_pipeline.ex`: the echo
  lifecycle's `on_fork/3` can refuse when a test says so.
- Capabilities: `hosting`, `engine`, `agents`.

## Consumers

- Axonn: its "Retry build" guide panel calls `retry_run/2` on a build
  that stopped with `:continuations_exhausted`; its catalog installs and the
  coder's codegen share one sandbox and now take turns.
- Reelsberry: no change needed. Its sandbox mix commands take turns the same
  way, and it may offer a retry through `retry_run/2` when it wants one.

Cost: one `:global` lock per mix command, held for that command; one
transaction per retry that copies each finished stage and artifact once.
Escape hatch: a product that does not want a retry never calls `retry_run/2`;
a command that must not wait is sent without `mix ` or through
`execute_in_sandbox` directly.
