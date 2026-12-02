# Changelog

## Unreleased

- Depends on `lagrange_boundary` at compile time: the `Lagrange.Engine` domain, `Lagrange.Deliverables`, `Lagrange.Tracing` and the test kit's boundaries have Boundary's checks on, no longer opted out, and the lib boundaries export the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`). `Lagrange.Engine.Flow.Info` is tagged `tier: :extension`: `Lagrange.Deliverables` reads a flow's steps through it.
- `Lagrange.Engine.Runs.reconcile/1` enqueues one pass of the run reconcile sweep, so a product no longer names `Lagrange.Engine.Workers.RunReconcileWorker`, which still works.
- BREAKING: a run's live topic names its tenant: `Events.topic/2` takes the tenant and the run id and answers `run:<tenant>:<run>`, and `Events.join/1` is replaced by `Events.join/2`, which answers `{:error, :not_this_tenants}` for a topic that does not name the tenant. `Experiments.subscribe/0` joins the operators' experiments topic. An event with no tenant is published on its run's tenant (`engine/FR-618`).

- Every role that works in the run's workspace ships with the harness's sub-agent tool, `Agent`, among its built-in tools (`agents/FR-550`). A `:tool_call` row of a sub-agent's call carries `"parent_tool_use_id"`, the call that spawned it; other rows have no such key (`engine/FR-545`).
- `Profiles.launch_opts/1` adds `fast: true` when the plan's cap grants fast output, and `values_json/1` records `"fast_output": true` then only (`model-access/FR-077`). A ladder rung may name a `model` the catalog holds; its attempt runs that model on the tier's provider unless only a tier above the cap binds it (`agents/FR-549`).
- `Run.:request` and `Gate.:answer` refuse with a `Lagrange.Engine.Port.AgentRuns.Refused` whose `detail` is the engine's reason, such as `{:gate_not_open, gate_id, state}`, in place of `Lagrange.Engine.Run.Request.Refused`, which nothing raises now; a refusal for an atom reason carries that atom in `detail` too. Its message is unchanged, `the run could not start: ` and the reason, so a JSON:API `detail` built from it reads the same. Match on `%Refused{detail: reason}` where a caller matched `%Run.Request.Refused{reason: reason}`; `mix lagrange_kernel.upgrade` rewrites such a match (`engine/FR-574`).
- `Lagrange.Engine.Flow.start/3` and `signal/4` refuse with a `Lagrange.Engine.Port.AgentRuns.Refused`, a start recording no run. `Flow.worker/0` and `Port.AgentRuns.stage_worker/0` name the Oban worker that runs a run's steps, `Port.AgentRuns.enqueue_stage/4` queues a chat run's stage, and `claim_slot/2`, `occupy_slot/2` and `slots/2` take and read a tenant's run slots, in place of `Flow.Runner`, `Workers.StageWorker` and `Admission` (`engine/FR-574`).
- BREAKING: `Lagrange.Engine.signal/4` is gone; signal a process run with `Lagrange.Engine.Flow.signal/4` and a chat run with `Lagrange.Engine.Port.AgentRuns.signal/4`. `Lagrange.Engine.stage_product/2`, `load_stage_products/1` and `stage_products_of/2` move to `Lagrange.Engine.StageProducts.get/2`, `load/1` and `of/2`, `run_environment_id/1` to `Lagrange.Engine.RunWorkspace.environment_id/1` and `now/0` to `Lagrange.Engine.Clock.now/0`; `mix lagrange_kernel.upgrade` moves each call (`engine/FR-574`).
- `Lagrange.Engine.Flow.start/3` admits a process run and queues its first step, taking `scope:`, `actor:` and `subject:`, and `Lagrange.Engine.Flow.signal/4` signals it (`engine/FR-574`).
- Replay keys move for roles that use `Lagrange.Engine.Roles.Method`, whose `__using__` injects the `sends:` class check on call variables (`model-access/FR-064`); re-record with `mix fix --golden`.
- `Lagrange.Engine.signal/4` answers `{:error, {:run_finished, state}}` for a run it finds over under the run's lock, in place of `:ok`, and `Lagrange.Engine.Port.AgentRuns.signal/4` refuses it with `%Refused{reason: :run_finished, detail: state}` also when the run ended between its read and the lock (`engine/FR-572`).
- A flow run whose person left fails without undoing its finished steps, and its failure detail names those with a compensation under `"compensation_pending"`. `Lagrange.Engine.compensate_run/2` runs them once as a member of the run's tenant whom the run's policies permit, and answers the detail with the results under `"compensated"` and `"compensation_failed"` (`engine/FR-571`).
- `Flow.status/2` answers `settings`, the run's pinned settings cast through its flow's schema, and `settings_version`, the row version they came from (`engine/FR-553`).
- A flow run pins its settings at admission: `Run.settings` holds its flow's code defaults under the tenant's current row and `Run.settings_version` that row's version, `nil` with no row; a step reads them as `Flow.Context.settings`, cast through the flow's schema, whatever the row says later (`engine/FR-553`).
- A settings write with an unknown key, a value of the wrong type or a choice outside its values is refused with one error on `values` per key, its `path` the key, and inserts nothing (`engine/FR-552`).
- `Lagrange.Engine.write_flow_settings/3` writes a tenant's next settings row for a flow, its values cast through the flow's `settings` schema and authorized by the flow's `policy` check; `current_flow_settings/2` and `flow_settings_history/2` read them (`engine/FR-552`).
- `Profiles.Changes.Version` numbers a multitenant row under the write's tenant (`engine/FR-552`).
- A flow's `settings` section declares the typed keys (`setting`, an Ash type with a default) and choices (`choice`, its values and a default) a tenant may set, and the `policy` check its row is written through; a choice without a default among its values fails compilation naming the flow and the choice (`engine/FR-552`).
- A flow declaring `on_bound(:park)` waits on the engine's `:bound_spent` gate when a step spends its verification bound, in place of failing `:verification_exhausted`; the gate carries the last verdict, does not expire, and `:try_again` reruns the step with a fresh bound (`engine/FR-561`).
- A run emits its end signal from `Lagrange.Engine.Signals` in the transaction of `complete`, `fail`, `strand`, `cancel`, `reroute` or `expire`, under the run's tenant; an expiry after a gate's expiry emits from the run's own `expire`, and a listener's failure fails the move (`engine/FR-559`).
- `Lagrange.Engine.Signals` declares `run_completed`, `run_failed`, `run_cancelled` and `run_expired`, each carrying `run_id`, `pipeline`, `step`, `subject_resource`, `subject_id`, `outcome` and `tenant_id` (`engine/FR-559`).
- `deadline` on a `wait` and on a job step takes `{module, function}`, called once as `(state, context)` when the wait or step begins; its `DateTime` is stored as the stage's `deadline_at`, and any other answer fails the step with `{:deadline_not_a_moment, {module, function}}` (`engine/FR-558`).
- `Runner.start/3` takes `subject: {resource, primary_key}`, read as the caller before admission; `Flow.runs_for/2` answers a record's runs newest first, and each event of such a run carries `subject_resource` and `subject_id` (`engine/FR-557`).
- Every event a flow run publishes, stored and on PubSub, names its step under `step`, beside `stage` and `role` with the same value; `stage` and `role` leave flow-run payloads in the first minor release after this one (`engine/FR-563`).
- A flow with no `:model` step and no `model` section runs with no conversation, takes no tenant model slot and is named after its module (`engine/FR-562`).
- A host's `config :lagrange_engine, :readers` overrides only the options it names; every other option keeps the engine's reader (`engine/FR-470`).
- `Lagrange.Engine.Explain` raises an `ArgumentError` naming the option and the role when an option has no reader, in place of a `MatchError`.
- A repair carries the failed checks' `failures/1` as text under `"sent_back_failures"`, and a stage resuming its role's session after a send-back is sent them after the `fragment.resume.sent_back` note, whatever its method places outside the task block.
- The down of `20261101215956_bound_expired_gate_read_across_tenants` runs: it creates the index in the migration's transaction (`platform/FR-104`).
- `Lagrange.Engine.Config.pipelines/0` and the event catalogue read `engine do` on the product's definition; a suite's `:pipelines` and `:event_sinks` keys replace it (`platform/FR-102`).
- The engine's defaults sit in the package, and `suite/0` names a suite's fakes (`platform/FR-079`).
- The language fragment names the declared product, and workspaces hold `.lagrange/plan.json`, read before the old path (`platform/FR-083`).
- `fragment.language` names the product from `Lagrange.Config.product_name/0`
  and takes a `product` variable; a profile overriding it may use it.
- `Lagrange.Engine.Test.FixtureProduct` ships in `lib/` (test env only), with
  `Lagrange.Engine.Test.FixtureProduct.Pipelines`, a registry naming it alone.
  Its routes add `:signing`, starting at the signer, and the parked
  `:imported`. `Generators.run(route: pipeline)` takes the pipeline's first
  unparked route (`testing/FR-312`).
- `Lagrange.Engine.Test.Generators` and `Lagrange.Engine.Test.GeneratorRows`
  ship in `lib/` (test env only), so a product builds projects, threads and
  runs without copying them. `Generators.Engine.*` and
  `Generators.Projects.project/1` are now `Generators.*`. The engine registers
  the `given:` names `:project`, `:thread` and `:run` under its
  `lagrange_given` app env (`testing/FR-310`).
- `Lagrange.Engine`'s `resources:` defaults `project`, `project_table`,
  `consumption` (`Lagrange.Engine.HostConsumption`) and `consumption_table`
  where they are read. With no `queues:` and no Oban running,
  `Lagrange.Engine.Config.queues/0` answers `Lagrange.Engine.Kernel.queues/0`,
  and the test kit's glue defaults to `Lagrange.Engine.Test.PlatformGlue`
  (`platform/FR-079`).

### Breaking

- `lagrange_engine/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `Lagrange.Engine.Port.AgentRuns.start_run/3` refuses with
  `{:error, %Lagrange.Engine.Port.AgentRuns.Refused{reason: atom, detail: term}}`
  in place of the bare reason, and `signal/4` sends a run a signal, refusing
  a run already over with `:run_finished` (`engine/FR-547`). Match on
  `%Refused{reason: reason}` where a caller matched the reason.
- `Lagrange.Engine.Admission` (`claim/2`, `occupy/2`, `open/2`,
  `reconcile/2`, `release/1`), `Lagrange.Engine.Flow.Runner` (`enqueue/2`,
  `enqueue/3`, `perform/1`, `start/3`), `Lagrange.Engine.Workers.StageWorker`
  (`enqueue/2`, `enqueue/3`, `enqueue/4`, `queued?/2`, `quiet_cancel?/1`,
  `settle/2`) and `Lagrange.Engine.Run.Request.Refused` (`message/1`) are
  internal: a run starts and is signalled through
  `Lagrange.Engine.Port.AgentRuns` (`engine/FR-547`).
  `mix lagrange_kernel.upgrade` moves a product's `Lagrange.Engine.signal/4`
  calls there.

- The example hooks a domain's examples compile to are `__lagrange_example__/0`,
  `__lagrange_examples__/0`, `__lagrange_suites__/0`, `__lagrange_skipped__/0`,
  `__lagrange_unbuildable__/0` and `__lagrange_domain_suite__/0`, from their
  `__axonn_*` names (`deployment/FR-099`).

- A product that registers no pipeline boots without config:
  `Lagrange.Engine.Roles.Model.Guard`'s `verify_at_boot?` defaults to
  whether any pipeline is registered, and `Lagrange.Engine.StageRunner`'s
  `concurrency`, `renew_ms` and `await_ms` default to 4, 30_000 and 0.
- `Lagrange.Engine.Test.Case` is public API, in `api.snapshot`.
- `Lagrange.Deliverables` is a Spark DSL with the same syntax. A declaration
  that names a flow twice, a deliverable twice, or a `Lagrange.Engine.Flow`
  module whose artifacts or start form lack a declared type or placeholder
  fails to compile.
- `Lagrange.Engine.Flow` is the one DSL entry point.
- The stop-grace boot message names the keys and no longer prints their
  values.

- `Lagrange.Engine.Kernel` holds the engine's queues and crontab;
  `Lagrange.Engine.Config.jobs/0` reads them from it for one pin
  (`platform/FR-072`).

- The examples formatter fails a run on a test key two modules hold under
  `LAGRANGE_PREPUSH` as well as `AXONN_PREPUSH`.
- The coverage formatter reads `LAGRANGE_ENGINE_TEST_COVERAGE`, else
  `AXONN_ENGINE_TEST_COVERAGE`, for this release (`testing/FR-292`).

### Breaking

- `Lagrange.Engine.Kernel` is declared `always:` in the engine's
  `lagrange_extensions` app env and starts what the kernel started by name:
  `boot/0` sets up tracing, `running/0` gives the drain its stages,
  `children/1` checks the flow queues against `oban:` and resumes
  interrupted steps. Its boot checks are `delegated_cli` and `stop_grace`
  under the extension's name.

- Internal, as only `Lagrange.Engine.Kernel` calls them now:
  `Lagrange.Engine.Flow.Resume.interrupted/0` and `interrupted/1`,
  `Lagrange.Engine.Flow.Runner.verify_queues!/1` and `verify_queues!/2`,
  `Lagrange.Engine.Roles.Model.Guard.verify_at_boot!/0`,
  `Lagrange.Engine.Runtime.verify_stop_grace!/0`,
  `Lagrange.Engine.StageRunner.running/1` and `Lagrange.Tracing.setup/0`.

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.Engine.Artifacts.record!/3`,
  `Lagrange.Engine.ClientError.ReportShape.window_seconds/0`,
  `Lagrange.Engine.ClientError.sources/0`,
  `Lagrange.Engine.Evals.Replays.pair_figures/2`,
  `Lagrange.Engine.Executor.Recording.Secrets.redaction/0`,
  `Lagrange.Engine.Executors.Model.deterministic?/0`,
  `Lagrange.Engine.Flow.Observability.slo_schema/0`,
  `Lagrange.Engine.Gate.dispositions/0`,
  `Lagrange.Engine.Pipeline.Info.retired_artifacts/1`,
  `Lagrange.Engine.Pipeline.conversation?/1`,
  `Lagrange.Engine.Pipeline.preflight/1`,
  `Lagrange.Engine.Pipeline.roles_requiring/1`,
  `Lagrange.Engine.Pipelines.artifact_values/0`,
  `Lagrange.Engine.Pipelines.cause_values/0`,
  `Lagrange.Engine.Pipelines.gate_values/0`,
  `Lagrange.Engine.Pipelines.layers/0`,
  `Lagrange.Engine.Pipelines.pass_values/0`,
  `Lagrange.Engine.Profiles.Profile.dump/1`,
  `Lagrange.Engine.Profiles.Profile.map_fields/0`,
  `Lagrange.Engine.Roles.Model.Identity.wrap/1`,
  `Lagrange.Engine.Roles.Model.ToolCalls.kept_bytes/0`,
  `Lagrange.Engine.Roles.Model.ToolCalls.offload_above/0`,
  `Lagrange.Engine.Roles.Model.reply_contracts/0`,
  `Lagrange.Engine.Roles.OutputContract.keys/1`,
  `Lagrange.Engine.Routes.Check.check!/1`, `Lagrange.Engine.Routes.for_size/1`,
  `Lagrange.Engine.RunWall.kinds/0`, `Lagrange.Engine.Start.estimate/3`,
  `Lagrange.Engine.Start.start/3`, `Lagrange.Engine.Walls.Detect.thresholds/0`,
  `Lagrange.Engine.Walls.Detect.writing_tools/0`,
  `Lagrange.Engine.Walls.code?/1` and
  `Lagrange.Tracing.Egress.allowed_events/0`.
- `Lagrange.Engine.Pipeline.Dsl` is removed: `use Lagrange.Engine.Flow`
  instead; the declaration inside is unchanged (`engine/FR-399`).
- Span and event names are `lagrange.*`: `lagrange.flow.<flow>.run`,
  `lagrange.flow.<flow>.step.<step>`, `lagrange.model.delegated_cli` and
  `lagrange.wall` replace their `axonn.*` names in this release; a query or
  trigger filtering on a span name needs the new one (`observability/FR-011`).
- Span attributes are `lagrange.*`. For this release the exporter also writes
  each one under its `axonn.*` name, so attribute queries keep working while
  they move.

## 0.1.0

### Breaking

- The pipeline DSL's `lifecycle survivors` option is gone, with
  `Lagrange.Engine.Pipelines.survivors/0`: no pipeline set it, and a
  suspension releases every waiting job of the run.
- `Lagrange.Engine.ProjectPlan`, `Lagrange.Engine.ProjectPlan.Shape` and
  `Lagrange.Engine.ProjectPlan.Steps` are gone from the engine, with
  `apply_changes/2`, `reasons/0`, `collected_key/1`, `contract_shape/0`,
  `digest/1`, `dropped?/1`, `empty/0`, `items?/1`, `key_for_path/1`,
  `normalise/1`, `parts/0`, `contract_entry/0`, `contract_entry/1`,
  `instruction/1`, `line/1`, `normalise/2`, `put/2` and the `Lagrange.Engine`
  code interface `revise_plan`, `latest_plan`, `plan_history` and `get_plan`:
  a project plan is a product's resource (`platform/FR-057`).
- `Lagrange.Engine.Roles.PromptSections.with_build/2` is `with_items/2`, and
  `with_direction/2` is `with_choice/2`.
- `Lagrange.Engine.Explain.write/0` is `write/1`, taking the root of the
  project whose pipelines it documents, and `root/0` is gone: the pages
  belong to that project, not to the Lagrange checkout.
