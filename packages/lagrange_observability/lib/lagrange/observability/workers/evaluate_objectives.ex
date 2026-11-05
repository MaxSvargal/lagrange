defmodule Lagrange.Observability.Workers.EvaluateObjectives do
  @moduledoc """
  The minute's health sweep, then every alert rule judged against the
  rollups (`observability/FR-005`, `FR-006`). Unique over the minute, so a
  slow pass is never overlapped by the next.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :observability, unique: [period: 60]

  @impl Oban.Worker
  def perform(_job) do
    Lagrange.Observability.Health.sweep()
    Lagrange.Observability.evaluate_objectives()
    Lagrange.Observability.HostDrift.evaluate()
    :ok
  end
end
