## Why

The lanes of 2026-11-05 reported that the package suites pass for the
wrong reasons:

- **Seven tests pass only on a rerun.** They failed in a full run and
  passed on `mix test --failed`. In the engine: `AgentRunStrandedTest`,
  `stage_lease_test.exs`, `compaction_pass_log_test.exs`, and one more
  that the surface lane did not name. In the kernel: `SlugTest`,
  `HttpTest` and `PasskeyTest`. Each is `async: true`. The engine three
  compare against the wall clock (`stage_lease_test.exs:235`, `:248`,
  `agent_run_stranded_test.exs:80`, `:543`,
  `compaction_pass_log_test.exs:66`). Run alone, the engine three passed
  15 times in a row (MEASURED 2026-11-05, `--repeat-until-failure 15`,
  26 tests, 7 to 19 s per run). So they fail only alongside other
  tests. In that run, a task the application starts at boot also
  crashed with `DBConnection.OwnershipError` ("cannot find ownership
  process ... started from Lagrange.Platform"). A process outside the
  sandbox touches the database during the suite. Every rerun pass
  hides a defect that the next lane pays for again.
- **The kernel's tests do not compile with warnings as errors.**
  `mix test test/lagrange/operators/passkey_test.exs --warnings-as-errors`
  exits 1 on `main`. The default value of `sign_in/3`'s last argument
  is never used (`packages/lagrange_kernel/test/lagrange/operators/passkey_test.exs:43`).
  The gate's compile step covers `lib` only (`ops/lib/gates.ex:242`),
  so nothing catches it.
- **A flow without identity options is tested only through its
  compiled options.** `engine/FR-562/S1` is graded by
  `packages/lagrange_engine/test/lagrange/engine/flow/process_defaults_test.exs`
  through `Info.conversation?`, `Info.capacity` and
  `Info.pipeline_name`. No run is admitted. The DSL schema of
  `conversation` and `capacity.holds_tenant_slot?` has no default
  (`packages/lagrange_engine/lib/lagrange/engine/pipeline/dsl/extension.ex:435-455`).
  Only `Pipeline.Info` supplies `true`
  (`packages/lagrange_engine/lib/lagrange/engine/pipeline/info.ex:55-67`).
  Any reader that goes around `Info` gets `nil` and silently drops the
  conversation or the tenant slot. Today every reader goes through
  `Info`, so the risk is latent.

This change comes after `split-the-flow-runtime-from-agent-words`,
which owns `engine/FR-562` and removed the schema defaults.

## What Changes

- **Each flaky test is fixed at its cause.** The oracle is the whole
  package suite repeated, not the test alone. The boot task that
  escapes the sandbox is found and allowed or stopped in tests.
- **Test files compile with warnings as errors in every lane** of the
  gate. The `passkey_test.exs:43` warning is removed.
- **A flow without identity options runs end to end like one that
  declares the defaults.** A gate check reports any read of those
  options that bypasses `Pipeline.Info`.

## Non-Goals

- Retrying tests. A rerun pass is never green.
- Putting the schema defaults back. `split-the-flow-runtime-from-agent-words`
  removed them on purpose.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1025`.
- `engine`: adds `engine/FR-573`, and narrows `engine/FR-562` to
  flows declared with steps (SCR-001, owner, 2026-11-06).

## Impact

- `ops`: the gate's test lanes pass `--warnings-as-errors`.
- `packages/lagrange_engine` and `packages/lagrange_kernel`: the seven
  tests and whatever shared state they expose, and a source rule for
  identity options.

## Consumers

- axonn, Reelsberry, RESHER: none. Lagrange's own gates only. Cost:
  none.
