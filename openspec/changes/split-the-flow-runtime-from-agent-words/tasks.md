## 1. Process defaults

- [x] 1.1 Add a transformer after `BuildSteps` in `Flow.Dsl.Extension` that, for a flow with no `:model` executor and no `model` section, sets `conversation: false`, `capacity: [holds_tenant_slot?: false]` and a `pipeline_name` from the module where the author wrote none; verify `engine/FR-562/S1`, `S2` and `S3`; oracle: setting the defaults whatever the author wrote makes S3's `conversation(true)` flow start with no thread.
  Fault-injection: `ProcessDefaults` set `conversation: false` over a declared value.
  Caught-by: `test/lagrange/engine/flow/process_defaults_test.exs` S3 (1 of 3 failed).
- [x] 1.2 Make the registry's duplicate `pipeline_name` error name both modules (`registry.ex:74-77`); verify with a registry test that compiles two flows `A.Capture` and `B.Capture`; oracle: a message that names only the pipeline leaves both module names out of the raised text.
  Fault-injection: the previous message, naming only that two pipelines share a name.
  Caught-by: `test/lagrange/engine/registry_test.exs` duplicate_name (1 of 5 failed).
- [x] 1.3 Drop `pipeline_name`, `conversation(false)` and `capacity(holds_tenant_slot?: false)` from the model-free examples in `packages/lagrange_engine/usage-rules/flows.md`, and keep the test fixtures that declare them, which now grade that an explicit option still wins; verify with `mix test` in `lagrange_engine`.

## 2. Flow words

- [x] 2.1 Add `Lagrange.Engine.Flow.status/2` answering `step`, the finished steps in order, open `asks` by step and the outcome under the caller's scope; verify `engine/FR-563/S1`; oracle: answering `current_stage` under its stored key leaves `step` out of S1's answer.
  Fault-injection: `status/2` answered `current_stage:` in place of `step:`.
  Caught-by: `test/lagrange/engine/flow/status_in_flow_words_test.exs` S1 (0 of 1 passed).
- [x] 2.2 Add a `step` key beside `stage` and `role` on every event and PubSub payload a flow run publishes, and write the removal in `packages/lagrange_engine/CHANGELOG.md`; verify `engine/FR-563/S2`; oracle: adding `step` only to `:stage_started` leaves it off S2's next-step payload of `:stage_finished`.
  A `run:` flow publishes no `:stage_*` events; its payloads are `artifact_recorded`, `gate_opened`, `gate_decided` and `terminal`, so `step` is set once on `RunEvent :emit` by `RunEvent.Changes.FlowWords`.
  Fault-injection: `FlowWords` named the step on `gate_opened` only.
  Caught-by: `test/lagrange/engine/flow/status_in_flow_words_test.exs` S2 (1 of 2 passed).
- [x] 2.3 Fix the `flow/signals.ex` moduledoc to `wait on: {:signal, name}`; verify `git grep -n "wait for:" packages/lagrange_engine` answers nothing.

## 3. Subject

- [x] 3.1 Add `subject_resource` and `subject_id` to `Run`, the `(tenant_id, subject_resource, subject_id)` index and its migration, the `subject` argument on `:admit_flow` and `opts[:subject]` on `Flow.Runner.start/3`; verify with `mix ash.codegen --check`. Migration `20261104235322_subject_on_runs`; storage graded by `test/lagrange/engine/flow/run_subject_test.exs`.
- [x] 3.2 Read the subject once with the caller's scope at admission and refuse a record the scope cannot read with a reason naming it; verify `engine/FR-557/S2`; oracle: reading the subject with `authorize?: false` admits S2's other-tenant record.
  Fault-injection: `SetSubject` read the subject with `authorize?: false`.
  Caught-by: `test/lagrange/engine/flow/run_subject_test.exs` S2 (3 of 4 passed).
- [x] 3.3 Add the `:for_subject` read and `Flow.runs_for/2`, newest first, and carry the subject on run events and PubSub payloads; verify `engine/FR-557/S1`; oracle: sorting by `id` ascending answers S1's older run first when a second run of the subject exists.
  Fault-injection: `:for_subject` sorted by `id` ascending.
  Caught-by: `test/lagrange/engine/flow/run_subject_test.exs` S1 (4 of 5 passed).

## 4. Deadline as a moment

- [x] 4.1 Accept `{module, function}` for `deadline` on `wait` and `step`, call it as `(state, context)` when the wait or step begins and store the answer in `Stage.deadline_at`; verify `engine/FR-558/S1`; oracle: calling the function on every check moves S1's moment when the test clock's tenant zone changes between checks.
  Fault-injection: the runner asked the deadline function on every check, past the stored `deadline_at`.
  Caught-by: `test/lagrange/engine/flow/deadline_moment_test.exs` S1 (0 of 2 passed).
- [x] 4.2 Fail the step with `{:deadline_not_a_moment, {module, function}}` when the answer is not a `DateTime`; verify `engine/FR-558/S2`; oracle: treating `nil` as no deadline leaves S2's run waiting.
  Fault-injection: an answer that is not a `DateTime` read as no deadline.
  Caught-by: `test/lagrange/engine/flow/deadline_moment_test.exs` S2 (1 of 2 passed).

## 5. Transition signals

- [x] 5.1 Add `Lagrange.Engine.Signals` with the run signals of design D5, each carrying the run, pipeline, step, subject, outcome and tenant; verify with `mix compile --warnings-as-errors` in `lagrange_engine`.
  Verified: 2026-11-05 `mix compile --warnings-as-errors` passed in `lagrange_engine`, once the unreachable clause in `Lagrange.Engine.Reuse.profile/4` that already failed it on `main` was removed.
- [x] 5.2 Declare `emit` on the `Run` updates `complete`, `fail`, `strand`, `cancel`, `reroute` and `expire`, with the tenant passed explicitly; verify `engine/FR-559/S1` and `S2`; oracle: emitting from `ExpireRunWithGate`'s after-commit hook instead of the run's `expire` action gives S2 no signal in the run's expiring transaction.
  Fault-injection: `ExpireRunWithGate` reacted with `run_expired` after `expire_run/3` committed, and `expire` lost `EmitEnd`.
  Caught-by: `test/lagrange/engine/flow/transition_signals_test.exs` S2 "a listener that refuses the expiry keeps the run parked" (1 of 3 failed).
  Fault-injection: `EmitEnd` emitted without `tenant: run.tenant_id`.
  Caught-by: `test/lagrange/engine/flow/transition_signals_test.exs` S2 "an expired run is not silent" (1 of 3 failed).

## 6. Gates

- [ ] 6.1 Run `mix precommit` and `openspec validate split-the-flow-runtime-from-agent-words --strict`.
  Deferred: time. Rerun once 2.2 and 3.2 to 5.2 land. On 2026-11-05 the diff-scoped `mix precommit` and `openspec validate --strict` passed; `mix gatehouse.run precommit --all` passed every step but `source_rules`, which exited on `:product under :lagrange_kernel is not set` in the telemetry rule.
