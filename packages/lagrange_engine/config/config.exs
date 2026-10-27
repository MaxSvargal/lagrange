import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

config :lagrange_engine, ash_domains: [Lagrange.Engine]

config :lagrange_engine, Lagrange.Engine,
  resources: [
    project: Lagrange.Engine.HostProject,
    project_table: "hosting_projects",
    consumption_table: "consumption_records",
    consumption:
      if(config_env() == :prod,
        do: Lagrange.Engine.HostConsumption,
        else: Lagrange.Engine.Standalone.Consumption
      )
  ]

if config_env() == :test do
  config :lagrange_engine, Lagrange.Engine, pipelines: Lagrange.Engine.Test.Pipelines
  config :lagrange_engine, Lagrange.Engine.Tenants.ActiveCache, ttl_ms: 0

  config :lagrange_engine, :pipelines, [Lagrange.Engine.Test.CausePipeline]
end

if config_env() == :test and
     Mix.Project.config()[:app] in [:lagrange_engine, :lagrange_test_kit_web, :reelsberry] do
  import_config "../../lagrange_platform/config/config.exs"

  config :lagrange_engine, Lagrange.Engine.Test, glue: Lagrange.Engine.Test.PlatformGlue

  config :lagrange_engine, :readers, %{
    subjects: {Lagrange.Engine.Pipelines, :subjects, 1},
    grants: {Lagrange.Engine.StageTools, :granted, 2},
    measured_by: {Lagrange.Engine.Escalation, :check, 2},
    judges: {Lagrange.Engine.Escalation, :at_send_back, 4},
    escalates_to: {Lagrange.Engine.Escalation, :at_send_back, 4},
    draft_keys: {Lagrange.Engine.Pipeline, :escalate, 2},
    continues_plan: {Lagrange.Engine.Roles.Model, :continues_plan?, 1},
    prompt_sections: {Lagrange.Engine.Roles.PromptSections, :with_items, 2},
    suggests_profile: {Lagrange.Engine.Profiles.Defaults, :for, 1},
    droughts: {Lagrange.Engine.Walls.Detect, :new, 1},
    workspace: {Lagrange.Engine.StageExecution, :execute, 2},
    run_kind: {Lagrange.Engine.Run.Kind, :expression, 2}
  }

  config :lagrange_engine, Lagrange.Engine,
    pubsub: Lagrange.Platform.PubSub,
    task_supervisor: Lagrange.Engine.TaskSupervisor,
    queues: [stages: 2, run_reconcile: 1, experiments: 1, trigger_convergence: 1],
    store: Lagrange.Engine.Store.Fake,
    workspace: Lagrange.Engine.Workspace.Fake,
    tenants: Lagrange.Engine.Tenants.Fake,
    meter: Lagrange.Engine.Meter.Fake,
    harness: Lagrange.Engine.Harness.Fake,
    models: Lagrange.Engine.Models.Fake

  config :lagrange_platform, Lagrange.Platform,
    pubsub: Lagrange.Platform.PubSub,
    task_supervisor: Lagrange.Engine.TaskSupervisor

  config :lagrange_platform, :spend_bound_consulters, %{
    run_budget: [Lagrange.Engine.Budget, Lagrange.Engine.Roles.Model],
    hard_limit: [Lagrange.Engine.Budget]
  }

  config :lagrange_engine, Lagrange.Engine.StageRunner,
    holds_connections?: true,
    concurrency: 2,
    lease_ms: 300,
    renew_ms: 100,
    resume_allowance: 2,
    await_ms: 1_000

  config :lagrange_engine, Lagrange.Engine.TenantAdmission, default_concurrent_run_cap: 5

  config :lagrange_engine, Lagrange.Engine.Profiles.Subjects,
    prompt_subjects: ~w(partial.platform.preamble partial.lane.environment)

  config :lagrange_engine, Lagrange.Engine.Pipeline, verification_bound: 3, continuation_bound: 10

  config :lagrange_engine, Lagrange.Engine.Roles.Model,
    verify_at_boot?: false,
    efforts: [planner: ~w(medium), coder: ~w(medium high), verifier: ~w(medium)]

  config :lagrange_engine, Lagrange.Engine.Runtime, stop_grace_ms: 1_000

  config :lagrange_engine, Lagrange.Engine.Profiles.Defaults,
    fast_model: "claude-haiku-4-5-20251001"

  config :lagrange_engine, Lagrange.Engine.Waiting,
    model: "claude-haiku-4-5-20251001",
    enabled: false

  config :lagrange_engine, Lagrange.Engine.Workers.CompactRunHistoryWorker,
    enabled?: false,
    idle_days: 30

  config :lagrange_engine, Lagrange.Engine.Prompt.Versions, cache: false
  config :lagrange_engine, Lagrange.Engine.Port.Fake, enabled: true
  config :lagrange_engine, Lagrange.Engine.Invariants, after_transition: false
  config :lagrange_engine, Lagrange.Tracing, enabled: false

  config :opentelemetry, traces_exporter: :none, processors: [{:otel_simple_processor, %{}}]
end
