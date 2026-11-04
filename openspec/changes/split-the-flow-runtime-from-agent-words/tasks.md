## 1. Process defaults

- [ ] 1.1 Add a transformer after `BuildSteps` in `Flow.Dsl.Extension` that, for a flow with no `:model` executor and no `model` section, sets `conversation: false`, `capacity: [holds_tenant_slot?: false]` and a `pipeline_name` from the module where the author wrote none; verify `engine/FR-549/S1`, `S2` and `S3`; oracle: setting the defaults whatever the author wrote makes S3's `conversation(true)` flow start with no thread.
- [ ] 1.2 Make the registry's duplicate `pipeline_name` error name both modules (`registry.ex:74-77`); verify with a registry test that compiles two flows `A.Capture` and `B.Capture`; oracle: a message that names only the pipeline leaves both module names out of the raised text.
- [ ] 1.3 Drop `pipeline_name`, `conversation(false)` and `capacity(holds_tenant_slot?: false)` from the model-free examples in `packages/lagrange_engine/usage-rules/flows.md`, and keep the test fixtures that declare them, which now grade that an explicit option still wins; verify with `mix test` in `lagrange_engine`.

## 2. Flow words

- [ ] 2.1 Add `Lagrange.Engine.Flow.status/2` answering `step`, the finished steps in order, open `asks` by step and the outcome under the caller's scope; verify `engine/FR-550/S1`; oracle: answering `current_stage` under its stored key leaves `step` out of S1's answer.
- [ ] 2.2 Add a `step` key beside `stage` and `role` on every event and PubSub payload a flow run publishes, and write the removal in `packages/lagrange_engine/CHANGELOG.md`; verify `engine/FR-550/S2`; oracle: adding `step` only to `:stage_started` leaves it off S2's next-step payload of `:stage_finished`.
- [ ] 2.3 Fix the `flow/signals.ex` moduledoc to `wait on: {:signal, name}`; verify `git grep -n "wait for:" packages/lagrange_engine` answers nothing.

## 3. Reactor boundary

- [ ] 3.1 Add a verifier answering `{:warn, message}` for a flow whose every step is `pure` or an `{:action, resource, action}` executor with no `ask`, `wait`, model or `branch` step, naming the flow and its steps; verify `engine/FR-551/S1` and `S2` with `Spark.Test.assert_dsl_warning/2`; oracle: ignoring `ask` in the check warns on S2's flow.
- [ ] 3.2 Add the `reactor_boundary {:accepted, reason}` option on the `flow` section, silencing the warning; verify with a fixture that declares it and `Spark.Test.refute_dsl_warnings/1`; oracle: reading the option from the wrong section warns on the fixture.
- [ ] 3.3 Add `mix lagrange.flows`, listing each flow with the defaults it took and its accepted boundary reason; verify with a task test over the fixtures of 1.1 and 3.2; oracle: listing declared options only shows S1's flow with no `conversation` value.

## 4. Subject

- [ ] 4.1 Add `subject_resource` and `subject_id` to `Run`, the `(tenant_id, subject_resource, subject_id)` index and its migration, the `subject` argument on `:admit_flow` and `opts[:subject]` on `Flow.Runner.start/3`; verify with `mix ash.codegen --check`.
- [ ] 4.2 Read the subject once with the caller's scope at admission and refuse a record the scope cannot read with a reason naming it; verify `engine/FR-557/S2`; oracle: reading the subject with `authorize?: false` admits S2's other-tenant record.
- [ ] 4.3 Add the `:for_subject` read and `Flow.runs_for/2`, newest first, and carry the subject on run events and PubSub payloads; verify `engine/FR-557/S1`; oracle: sorting by `id` ascending answers S1's older run first when a second run of the subject exists.

## 5. Deadline as a moment

- [ ] 5.1 Accept `{module, function}` for `deadline` on `wait` and `step`, call it as `(state, context)` when the wait or step begins and store the answer in `Stage.deadline_at`; verify `engine/FR-558/S1`; oracle: calling the function on every check moves S1's moment when the test clock's tenant zone changes between checks.
- [ ] 5.2 Fail the step with `{:deadline_not_a_moment, {module, function}}` when the answer is not a `DateTime`; verify `engine/FR-558/S2`; oracle: treating `nil` as no deadline leaves S2's run waiting.

## 6. Transition signals

- [ ] 6.1 Add `Lagrange.Engine.Signals` with the gate and run signals of design D6, each carrying the run, pipeline, step, gate kind, subject, outcome and tenant; verify with `mix compile --warnings-as-errors` in `lagrange_engine`.
- [ ] 6.2 Declare `emit` in the after-action phase on `Gate` `open`, `decide`, `reject`, `expire` and `cancel`, passing the gate's tenant; verify `engine/FR-559/S3`; oracle: emitting after commit delivers S3's gate-decided signal although the decide rolled back.
- [ ] 6.3 Declare `emit` on the `Run` updates `complete`, `fail`, `strand`, `cancel`, `reroute` and `expire`, with the tenant passed explicitly; verify `engine/FR-559/S1` and `S2`; oracle: emitting from `ExpireRunWithGate`'s after-commit hook instead of the run's `expire` action gives S2 no signal in the run's expiring transaction.

## 7. Signal key

- [ ] 7.1 Add `signal_name` and `signal_key` to `RunEvent` with the partial unique identity where the key is not null, and its migration; verify with `mix ash.codegen --check`.
- [ ] 7.2 Add `deliver/4` with `key:`, checking under the run lock for a delivered key and answering `:duplicate` with no event and no check; verify `engine/FR-560/S1` and `S2`; oracle: checking the key outside the lock lets S1's two concurrent deliveries both wake the run, and matching on a nil key answers S2's second delivery `:duplicate`.

## 8. Gates

- [ ] 8.1 Run `mix precommit` and `openspec validate split-the-flow-runtime-from-agent-words --strict`.
