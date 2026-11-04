## Context

The rule check at the finish (`verification/FR-1021`) compares numbers
the gates already have. A refactor needs a behavioural comparison, and
the cheapest inputs are the ones the test suite already produces.

## Decisions

- **Golden master from the suite's own calls, on both sides.** Writing
  property generators for every public function is work no maintenance
  draft will do. Replaying recorded calls in a bare VM would run them
  outside their test's setup (sandbox, fixtures, Mox, app env), and both
  base recordings would agree on the same wrong value. So the same tests
  run on the base and on the diff, and the traces are compared.
- **Scope from the mutation runner.** `Gatehouse.Mutation.Scope.select/2`
  already finds the clauses the diff touches in `mutation: [sources:]`;
  their `:def` functions are traced. `Gatehouse.Tests.Closure` and
  `Affected --since` pick the tests that reach those modules. The default
  `source_dirs` of `gatehouse_openspec` holds `test/support`, so a rule's
  production paths are read from the mutation sources, not from it.
- **Deterministic order.** A fixed `--seed` and `--max-cases 1` make the
  same tests run in the same order; calls are keyed by test, function
  and call index, so which calls are kept does not depend on scheduling.
- **Tracing per session.** `:trace.session_create/3` with
  `:trace.function/4` and `:trace.process/4` (OTP 27 and later) keeps the
  trace to this run, unlike the global `:erlang.trace_pattern`. Match
  specs `{:return_trace}` and `{:exception_trace}` give results and
  raised errors. `Gatehouse.Tests.Tracer` sits beside
  `Gatehouse.Tests.Recorder`, runs with `message_queue_data: :off_heap`,
  enforces `max_calls` itself by switching a function's pattern off, and
  flushes with `:trace.delivered` at each test's end. The kit only
  attaches it on `GATEHOUSE_TRACE`, since it does not depend on
  `gatehouse`.
- **Drop what cannot compare.** Values holding processes, references,
  functions or ports differ across VMs. A call whose result differs
  between two base runs is non-deterministic. Each drop is counted, so a
  refactor proven on 3% of its calls is visible as such.
- **Queries are printed, not graded.** `LagrangeTestKit.Queries` counts
  queries per test; a refactor that adds one is worth a person's look,
  but the same results mean the behaviour held.

## Reuse record

- `Gatehouse.Mutation.Scope`, `Gatehouse.Tests.Closure`, `Affected`,
  `Gatehouse.Tests.Recorder`'s place and attach pattern,
  `LagrangeTestKit.Queries`.
- `mix gatehouse.openspec.rule check` (`verification/FR-1021`).

## Risks / Trade-offs

- **Return tracing disables tail-call optimisation** for the traced
  functions, so deep recursion grows the stack. Only touched functions
  are traced, under `max_calls`.
- **State outside the trace** (ETS, a GenServer's state, a query through
  a proxy process) is not compared. The results of the traced calls are.
- **A changed error message is a changed result.** That is correct for
  a refactor; a draft that means to change it is not a refactor.
- **Three test runs cost time.** Only checked refactors pay it, and only
  for the tests that reach the touched modules.

## Enforcement

The task exits non-zero on a changed result; the rule finding is a
status check finding. Both tested per scenario.

## Deferred

The whole draft, by the owner's simplification review (2026-11-05). Its
only reader is a standing rule over production code
(`approve-small-work-by-a-standing-rule`), which is itself deferred and
unbuilt. Build it once standing rules are on the base and a product
writes a rule whose paths cover its mutation sources.

## Open Questions

None.
