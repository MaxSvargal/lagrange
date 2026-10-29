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
  def running, do: StageRunner.running()

  defp ok(_result), do: :ok

  defp resume_interrupted_steps do
    if Lagrange.Config.get_env(:lagrange_model_access, :resume_interrupted_steps?, true),
      do: Flow.Resume.interrupted()
  end
end
