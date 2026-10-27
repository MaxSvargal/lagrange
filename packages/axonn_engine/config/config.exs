import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

config :axonn_engine, ash_domains: [Axonn.Engine]
if config_env() in [:dev, :test] do
  config :axonn_engine, Axonn.Engine,
    resources: [
      project: Axonn.Engine.HostProject,
      project_table: "hosting_projects",
      consumption_table: "consumption_records",
      consumption: Axonn.Engine.Standalone.Consumption
    ]
end

if config_env() == :test do
  config :axonn_engine, Axonn.Engine, pipelines: Axonn.Engine.Test.Pipelines
  config :axonn_engine, Axonn.Engine.Tenants.ActiveCache, ttl_ms: 0

  config :axonn_engine, :pipelines, [Axonn.Engine.Test.CausePipeline]
end

if config_env() == :test and Mix.Project.config()[:app] in [:axonn_engine, :axonn_test_kit_web, :reelsberry] do
  import_config "../../axonn_platform/config/config.exs"

  config :axonn_engine, Axonn.Engine.Test, glue: Axonn.Engine.Test.PlatformGlue

  config :axonn_engine, :readers, %{
    subjects: {Axonn.Engine.Pipelines, :subjects, 1},
    grants: {Axonn.Engine.StageTools, :granted, 2},
    measured_by: {Axonn.Engine.Escalation, :check, 2},
    judges: {Axonn.Engine.Escalation, :at_send_back, 4},
    escalates_to: {Axonn.Engine.Escalation, :at_send_back, 4},
    draft_keys: {Axonn.Engine.Pipeline, :escalate, 2},
    continues_plan: {Axonn.Engine.Roles.Model, :continues_plan?, 1},
    prompt_sections: {Axonn.Engine.Roles.PromptSections, :with_build, 2},
    suggests_profile: {Axonn.Engine.Profiles.Defaults, :for, 1},
    droughts: {Axonn.Engine.Walls.Detect, :new, 1},
    workspace: {Axonn.Engine.StageExecution, :execute, 2},
    run_kind: {Axonn.Engine.Run.Kind, :expression, 2}
  }

  config :axonn_engine, Axonn.Engine,
    pubsub: Axonn.Platform.PubSub,
    task_supervisor: Axonn.Engine.TaskSupervisor,
    queues: [stages: 2, run_reconcile: 1, experiments: 1, trigger_convergence: 1],
    store: Axonn.Engine.Store.Fake,
    workspace: Axonn.Engine.Workspace.Fake,
    tenants: Axonn.Engine.Tenants.Fake,
    meter: Axonn.Engine.Meter.Fake,
    harness: Axonn.Engine.Harness.Fake,
    models: Axonn.Engine.Models.Fake

  config :axonn_platform, Axonn.Platform,
    pubsub: Axonn.Platform.PubSub,
    task_supervisor: Axonn.Engine.TaskSupervisor

  config :axonn_platform, :spend_bound_consulters, %{
    run_budget: [Axonn.Engine.Budget, Axonn.Engine.Roles.Model],
    hard_limit: [Axonn.Engine.Budget]
  }

  config :axonn_engine, Axonn.Engine.StageRunner,
    holds_connections?: true,
    concurrency: 2,
    lease_ms: 300,
    renew_ms: 100,
    resume_allowance: 2,
    await_ms: 1_000

  config :axonn_engine, Axonn.Engine.TenantAdmission, default_concurrent_run_cap: 5

  config :axonn_engine, Axonn.Engine.Profiles.Subjects,
    prompt_subjects: ~w(partial.platform.preamble partial.lane.environment)

  config :axonn_engine, Axonn.Engine.Pipeline, verification_bound: 3, continuation_bound: 10

  config :axonn_engine, Axonn.Engine.Roles.Model,
    verify_at_boot?: false,
    efforts: [planner: ~w(medium), coder: ~w(medium high), verifier: ~w(medium)]

  config :axonn_engine, Axonn.Engine.Runtime, stop_grace_ms: 1_000
  config :axonn_engine, Axonn.Engine.Profiles.Defaults, fast_model: "claude-haiku-4-5-20251001"
  config :axonn_engine, Axonn.Engine.Waiting, model: "claude-haiku-4-5-20251001", enabled: false
  config :axonn_engine, Axonn.Engine.Workers.CompactRunHistoryWorker, enabled?: false, idle_days: 30
  config :axonn_engine, Axonn.Engine.Prompt.Versions, cache: false
  config :axonn_engine, Axonn.Engine.Port.Fake, enabled: true
  config :axonn_engine, Axonn.Engine.Invariants, after_transition: false
  config :axonn_engine, Axonn.Tracing, enabled: false

  config :opentelemetry, traces_exporter: :none, processors: [{:otel_simple_processor, %{}}]
end
