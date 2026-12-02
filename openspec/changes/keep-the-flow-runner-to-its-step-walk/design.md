## Context

`Lagrange.Engine.Flow.Runner` runs a flow's steps from its stage jobs. It
is `@moduledoc tier: :internal`
(`packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:14`); products
reach it through `Lagrange.Engine.Flow`
(`packages/lagrange_engine/lib/lagrange/engine/flow.ex:48` delegates
`start_child/4` to `Runner.start_detached/4`). This change extends the
approved `run-a-flow-through-one-deep-interface`, whose metric "`flow/runner.ex`
lines: 1,310 today; target 900 or fewer" rests on its task 3.1 spike only.
It does not edit that change.

## Evidence (MEASURED 2026-11-24)

On `origin/main` 526adf831:

| Block | Lines | Range in `runner.ex` | Callers outside the block |
|---|---|---|---|
| Step walk (`perform`, `dispatch`, `stride`, `run_step`, `finish!`, `body`, `execute`, `failed`) | about 560 | 47-560, 652-792 | Oban, `Flow` |
| Provider jobs (`submitted`, `check_job`, `job_result`, `polled`, `cancel_job`, `cost`) | 89 | 562-650 | `run_step` at :457 |
| Compensation (`compensable/1`, `compensate_as/4`, `compensate`, `emit_event`) | 79 | 793-871 | `failed` at :769; 2 files outside call `compensable/1`, 1 calls `compensate_as/4` |
| `map` steps (`start_map`, `items`, `run_child`, `join/4`, `joined`, `children`, `standings`) | 135 | 873-1007 | `dispatch` at :322 |
| Waits (`check`, `watch`, `waited`, `deadline`, `condition`, `taken`, `pend`, `next_check`, `earliest`, `settle_wait!`, `wake!`) | 184 | 1009-1192 | `dispatch` at :301 |
| Detached children (`start_child`, `started`, `join_detached`, `join_child`, `start_detached/4`, `join/2`, `cancel_child`) | 137 | 1194-1330 | `Flow.start_child/4`; `finish!` |
| Row and transaction helpers (`record!`, `row`, `key`, `version`, `flush`, `complete!`, `enqueue!`, `transact`, `stage`, `state`) | 138 | 1332-1469 | every block (57 call sites in the file) |

- File total: 1,469 lines, 9 public functions (`def`), 111 private
  function heads (`grep -c '^  defp '`).
- Blocks movable whole: 89 + 79 + 135 + 184 + 137 + 138 = 762 lines, which
  leaves about 707 plus the delegates.
- Each moved block calls back into the walk's primitives: `failed` (2 to
  3 calls per block), `advance` (waits, `map`), `close!`, `release!` and
  `settled!` (jobs), `ask!` and `body` (`map`). Counted with
  `sed -n RANGE runner.ex | grep -o '[a-z_]*[!?]\?('`.
- Tests that drive these blocks, in `packages/lagrange_engine/test/`:
  `lagrange/engine/flow/runner_test.exs` (compensation),
  `lagrange/engine/flow/deadline_moment_test.exs` (waits),
  `lagrange/engine/flow/detached_child_test.exs` (detached),
  `lagrange/engine/flow/actor_gone_compensation_test.exs`,
  `promoted/let_flows_ask_rerun_and_choose/let_flows_ask_rerun_and_choose_test.exs`
  (asks, variants, provider jobs through `support/fixtures/ask_flows.ex`),
  and the `map :each` and `map :scripts` fixtures
  (`support/fixtures/flows.ex:190`, `support/fixtures/ask_flows.ex:144`).
  No test names a `map` step's join count or a provider job's poll path
  directly, so task 1.1 adds characterization tests for both first.

## After the move (MEASURED 2026-12-03)

On the lane branch at dce5d01a2d, `wc -l` and `grep -c '^  def '`:

| Module | Lines | `def` heads | `defdelegate` |
|---|---|---|---|
| `Flow.Runner` (`runner.ex`) | 737 | 24 | 4 |
| `Flow.Runner.Record` | 170 | 12 | 0 |
| `Flow.Runner.Jobs` | 111 | 2 | 0 |
| `Flow.Runner.Compensation` | 114 | 6 | 0 |
| `Flow.Runner.Map` | 160 | 4 | 0 |
| `Flow.Runner.Detached` | 159 | 5 | 0 |
| `Flow.Runner.Waits` | 211 | 10 | 0 |

- `runner.ex` is 737 lines, under the 750 bound.
- Each new module names `Flow.Runner` only in an `alias` and calls it
  remotely; none has an `import` or `require` of it. The
  `mix xref graph --label compile-connected` and `mix gatehouse.api`
  checks did not run in the lane (operator mode: no compile); the
  orchestrator runs them.

## Decisions

### D1. Move blocks whole, by what they do

Each block moves verbatim into one module under
`lib/lagrange/engine/flow/runner/`, `@moduledoc tier: :internal`. No
function is rewritten while it moves; a renamed private function becomes
public only with `@doc false`.

### D2. The target interface

| Module | Functions the runner calls |
|---|---|
| `Lagrange.Engine.Flow.Runner` | public as today: `verify_queues!/0`, `enqueue/3`, `start/3`, `perform/1`, and delegates `compensable/1`, `compensate_as/4`, `start_detached/4`, `join/2` |
| `Flow.Runner.Record` | `record!/3`, `row/3`, `flush/2`, `complete!/1`, `enqueue!/3`, `transact/1`, `stage/4`, `state/2`, `key/2`, `version/1` |
| `Flow.Runner.Jobs` | `submitted/5`, `check_job/3`, `cancel_job/2` |
| `Flow.Runner.Compensation` | `compensable/1`, `compensate_as/4`, `compensate_failed/2` (today the `Enum.each` at :769) |
| `Flow.Runner.Map` | `start_map/2`, `join/4` |
| `Flow.Runner.Waits` | `check/3` |
| `Flow.Runner.Detached` | `start_child/3`, `join_detached/2`, `start_detached/4`, `join/2` |

`ctx` stays the map `perform/1` builds; every function above takes it as
its first argument where it does today.

### D3. Calls back into the walk are runtime calls only

The walk's primitives a moved block needs (`failed`, `advance`, `close!`,
`release!`, `settled!`, `ask!`, `body`, `successor`, `context`) stay in
`Flow.Runner` as `@doc false def`. A moved module calls them by remote
call only: no `import`, `require`, macro or struct of `Flow.Runner`, so
`mix xref graph --label compile-connected` gains no edge.
`Flow.Runner.Record` calls no other runner module.

Rejected: moving the primitives into a seventh module so the calls run
one way. They are the walk itself (`failed` enqueues compensation,
`advance` enqueues the next step), so the walk would leave the runner and
the runner would become a pass-through.

### D4. Order against the parent change

`run-a-flow-through-one-deep-interface` tasks 3.1 to 3.3 add `reactor:`
to the step's executor, which touches `body` and `execute` in the walk.
This change moves neither, so the two do not conflict in content, only
in file. Landing this first lets task 3.1 measure the smaller runner.

## Reuse record

- `split-the-runner-by-responsibility` (the loop runner): the same
  move-whole pattern and the same no-test-changes oracle; reused.
- `Lagrange.Engine.Events.transact/2`: stays the one transaction entry,
  called from `Record.transact/1`.

## Risks / Trade-offs

- A moved private function that two blocks shared lands in the wrong
  module and gains a cross call. Mitigation: task 1.2 moves `Record` first
  and runs the suite before any block moves.
- `@doc false def` primitives widen what other engine modules could call.
  Mitigation: the runner stays `tier: :internal`, and the
  `boundary.packages` step already refuses a call from another package.
