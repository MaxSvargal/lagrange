import Config

import_config "../../lagrange_kernel/config/config.exs"
import_config "../../lagrange_billing/config/billing.exs"
import_config "../../lagrange_storage/config/storage.exs"

config :lagrange_engine, Lagrange.Engine.Test, glue: Lagrange.Engine.Test.PlatformGlue

config :lagrange_engine, Lagrange.Engine,
  pubsub: Lagrange.Platform.PubSub,
  task_supervisor: Lagrange.Engine.TaskSupervisor,
  queues: [stages: 2, run_reconcile: 1, experiments: 1, trigger_convergence: 1]

config :lagrange_kernel, Lagrange.Platform,
  pubsub: Lagrange.Platform.PubSub,
  task_supervisor: Lagrange.Engine.TaskSupervisor

config :lagrange_engine, Lagrange.Engine.StageRunner,
  concurrency: 2,
  lease_ms: 300,
  renew_ms: 100,
  resume_allowance: 2

config :lagrange_engine, Lagrange.Engine.Profiles.Subjects,
  prompt_subjects: ~w(partial.platform.preamble partial.lane.environment)

config :lagrange_engine, Lagrange.Engine.Roles.Model,
  efforts: [planner: ~w(medium), coder: ~w(medium high), verifier: ~w(medium)]

config :lagrange_engine, Lagrange.Engine.Runtime, stop_grace_ms: 1_000

config :lagrange_engine, Lagrange.Engine.Port.Fake, enabled: true

config :opentelemetry, traces_exporter: :none, processors: [{:otel_simple_processor, %{}}]
