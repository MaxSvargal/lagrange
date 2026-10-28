defmodule Lagrange.Engine.Kernel do
  @moduledoc """
  The engine every product runs and never registers (`platform/FR-072`): its
  supervisor, the queues its workers run on and its crontab.
  """
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def children(_options), do: [Lagrange.Engine.Supervisor]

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

end
