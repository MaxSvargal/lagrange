defmodule Axonn.Observability.Workers.EvaluateObjectives do
  @moduledoc """
  The minute's health sweep, then every alert rule judged against the
  rollups (`observability/FR-005`, `FR-006`). Unique over the minute, so a
  slow pass is never overlapped by the next.
  """
  use Oban.Worker, queue: :observability, unique: [period: 60]

  @impl Oban.Worker
  def perform(_job) do
    Axonn.Observability.Health.sweep()
    Axonn.Observability.evaluate_objectives()
    Axonn.Observability.HostDrift.evaluate()
    :ok
  end
end
