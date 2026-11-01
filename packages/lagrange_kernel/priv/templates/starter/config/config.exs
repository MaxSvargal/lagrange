import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

config :lagrange_kernel, product: MyApp.Product

config :my_app,
  ecto_repos: [MyApp.Repo],
  ash_domains: [MyApp.Notes]

config :lagrange_kernel,
  ash_domains: [
    Lagrange.Accounts,
    Lagrange.Tenancy,
    Lagrange.Metering,
    Lagrange.Operators,
    Lagrange.Verification,
    Lagrange.Outbox,
    Lagrange.Webhooks
  ]

config :lagrange_billing, ash_domains: [Lagrange.Billing]
config :lagrange_storage, ash_domains: [Lagrange.Assets]

config :lagrange_engine, ash_domains: [Lagrange.Engine]
config :lagrange_model_access, ash_domains: [Lagrange.ModelAccess]

config :my_app, MyApp.Repo,
  migration_apps: [
    :lagrange_kernel,
    :lagrange_billing,
    :lagrange_storage,
    :lagrange_model_access,
    :lagrange_engine,
    :my_app
  ]

config :lagrange_resource,
  repo: MyApp.Repo,
  tenant_source: Lagrange.Tenancy,
  effects_outbox: Lagrange.Outbox,
  operator_access: [
    operator_check: Lagrange.Operators.Checks.ActorIsOperator,
    step_up_check: Lagrange.Operators.Checks.RecentSecondFactor,
    audit_change: Lagrange.Operators.Changes.Audit,
    house_work_validation: Lagrange.Operators.Validations.HouseWorkOnly,
    operator: Lagrange.Operators.Operator
  ]

config :lagrange_kernel, Lagrange.Platform,
  pubsub: MyApp.PubSub,
  task_supervisor: Lagrange.TaskSupervisor

config :lagrange_engine, Lagrange.Engine,
  pipelines: MyApp.Pipelines,
  pubsub: MyApp.PubSub,
  task_supervisor: Lagrange.TaskSupervisor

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

config :lagrange_kernel, :spend_bound_consulters, %{
  run_budget: [Lagrange.Engine.Budget, Lagrange.Engine.Roles.Model],
  hard_limit: [Lagrange.Engine.Budget]
}

config :lagrange_engine, Lagrange.Engine.StageRunner,
  holds_connections?: true,
  concurrency: 4,
  lease_ms: 90_000,
  renew_ms: 30_000,
  resume_allowance: 3,
  await_ms: 0

config :lagrange_engine, Lagrange.Engine.TenantAdmission, default_concurrent_run_cap: 5
config :lagrange_engine, Lagrange.Engine.Pipeline, verification_bound: 3, continuation_bound: 10
config :lagrange_engine, Lagrange.Engine.Roles.Model, efforts: [summarizer: ~w(medium)]
config :lagrange_engine, Lagrange.Engine.Runtime, stop_grace_ms: 10_000

config :lagrange_engine, Lagrange.Engine.Profiles.Defaults,
  fast_model: "claude-haiku-4-5-20251001"

config :lagrange_engine, Lagrange.Engine.Waiting,
  model: "claude-haiku-4-5-20251001",
  enabled: false

config :lagrange_engine, Lagrange.Engine.Workers.CompactRunHistoryWorker,
  enabled?: false,
  idle_days: 30

config :lagrange_engine, Lagrange.Engine.Invariants, after_transition: false

config :lagrange_kernel, Lagrange.Tenancy.Tenant,
  member_resource: Lagrange.Accounts.Membership,
  period_platform_tokens: Lagrange.Billing.Calculations.PeriodPlatformTokens

config :lagrange_storage, Lagrange.Assets.Asset,
  project_resource: Lagrange.Platform.Standalone.Project

config :lagrange_kernel, Lagrange.Tenancy.Lifecycle,
  participants: [
    Lagrange.Billing.TenantLifecycle,
    Lagrange.Accounts.TenantLifecycle,
    Lagrange.Metering.TenantLifecycle,
    Lagrange.Storage.TenantLifecycle
  ]

import_config "#{config_env()}.exs"
