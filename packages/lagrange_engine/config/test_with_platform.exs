import Config

import_config "../../lagrange_platform/config/config.exs"

config :lagrange_engine, Lagrange.Engine.Test, glue: Lagrange.Engine.Test.PlatformGlue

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

config :lagrange_kernel, Lagrange.Platform,
  pubsub: Lagrange.Platform.PubSub,
  task_supervisor: Lagrange.Engine.TaskSupervisor

config :lagrange_engine, Lagrange.Engine.StageRunner,
  concurrency: 2,
  lease_ms: 300,
  renew_ms: 100,
  resume_allowance: 2,
  await_ms: 1_000

config :lagrange_engine, Lagrange.Engine.Profiles.Subjects,
  prompt_subjects: ~w(partial.platform.preamble partial.lane.environment)

config :lagrange_engine, Lagrange.Engine.Roles.Model,
  verify_at_boot?: false,
  efforts: [planner: ~w(medium), coder: ~w(medium high), verifier: ~w(medium)]

config :lagrange_engine, Lagrange.Engine.Runtime, stop_grace_ms: 1_000

config :lagrange_engine, Lagrange.Engine.Prompt.Versions, cache: false
config :lagrange_engine, Lagrange.Engine.Port.Fake, enabled: true
config :lagrange_engine, Lagrange.Tracing, enabled: false

config :opentelemetry, traces_exporter: :none, processors: [{:otel_simple_processor, %{}}]
