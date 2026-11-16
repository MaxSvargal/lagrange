defmodule Lagrange.Engine.Kernel do
  @moduledoc """
  The engine every product runs and never registers (`platform/FR-072`): its
  supervisor and the resume of interrupted steps, the queues its workers run
  on, its crontab, its boot checks, tracing and the stages a drain waits for.
  """
  @behaviour Lagrange.Extension

  alias Lagrange.Engine.{Flow, Roles, Runtime, StageRunner}

  @impl Lagrange.Extension
  def children(options) do
    queues = options[:oban][:queues]
    if is_list(queues), do: :ok = Flow.Runner.verify_queues!(queues)

    [
      Lagrange.Engine.Supervisor,
      Supervisor.child_spec({Task, &resume_interrupted_steps/0},
        id: :resume_interrupted_steps,
        restart: :temporary
      )
    ]
  end

  @impl Lagrange.Extension
  def queues, do: [stages: 10, run_reconcile: 1, experiments: 1, trigger_convergence: 4]

  @impl Lagrange.Extension
  def crontab do
    [
      {"* * * * *", Lagrange.Engine.Workers.RunReconcileWorker},
      {"* * * * *", Lagrange.Engine.Workers.BudgetLiftWorker},
      {"*/15 * * * *", Lagrange.Engine.Evals.Experiments.GuardrailWorker},
      {"17 4 * * *", Lagrange.Engine.Workers.RawCaptureSweepWorker},
      {"47 4 * * *", Lagrange.Engine.Workers.CompactRunHistoryWorker}
    ]
  end

  @impl Lagrange.Extension
  def boot_checks do
    [
      delegated_cli: fn -> ok(Roles.Model.Guard.verify_at_boot!()) end,
      stop_grace: fn -> ok(Runtime.verify_stop_grace!()) end
    ]
  end

  @impl Lagrange.Extension
  def boot, do: Lagrange.Tracing.setup()

  @impl Lagrange.Extension
  def config_keys do
    [
      {:lagrange_engine, Lagrange.Engine.Workers.CompactRunHistoryWorker,
       [
         enabled?: [
           type: :boolean,
           variable: "LAGRANGE_RUN_HISTORY_COMPACTION_ENABLED",
           former: ["<APP>_RUN_HISTORY_COMPACTION_ENABLED"],
           parse: &(&1 == "true")
         ]
       ]},
      {:lagrange_engine, Lagrange.Tracing,
       [
         enabled: [
           type: :boolean,
           variable: "LAGRANGE_TRACING",
           former: ["<APP>_TRACING"],
           parse: &%{"1" => true, "0" => false}[&1]
         ]
       ]}
    ]
  end

  @impl Lagrange.Extension
  def running, do: StageRunner.running()

  @impl Lagrange.Extension
  def suite do
    [
      config: [
        {:lagrange_engine, Lagrange.Engine,
         [
           harness: Lagrange.Engine.Harness.Fake,
           models: Lagrange.Engine.Models.Fake,
           store: Lagrange.Engine.Store.Fake,
           workspace: Lagrange.Engine.Workspace.Fake,
           tenants: Lagrange.Engine.Tenants.Fake,
           meter: Lagrange.Engine.Meter.Fake
         ]},
        {:lagrange_engine, Lagrange.Engine.Roles.Model, [verify_at_boot?: false]},
        # The node's keeper is no test's process: a timed renewal reads outside
        # every sandbox. A test renews with its own keeper and `tick_now/1`.
        {:lagrange_engine, Lagrange.Engine.StageRunner, [await_ms: 1_000, renew_ms: :infinity]},
        {:lagrange_engine, Lagrange.Engine.Tenants.ActiveCache, [ttl_ms: 0]},
        {:lagrange_engine, Lagrange.Engine.Prompt.Versions, [cache: false]},
        {:lagrange_engine, Lagrange.Tracing, [enabled: false]},
        # The resume runs at boot, before a test owns a connection: in a suite
        # it would read outside every sandbox. Model access sets the same row.
        {:lagrange_model_access, :resume_interrupted_steps?, false}
      ]
    ]
  end

  defp ok(_result), do: :ok

  defp resume_interrupted_steps do
    if Lagrange.Config.get_env(:lagrange_model_access, :resume_interrupted_steps?, true),
      do: Flow.Resume.interrupted()
  end
end
