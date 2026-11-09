defmodule Lagrange.Observability.Workers.SweepNotices do
  @moduledoc """
  Resolves each firing `resolves: :notice` alert whose `:notify_operators`
  run is done (`observability/FR-012`). A notice still waiting on its
  delivery stays firing, and a delivery that finds its alert resolved sends
  nothing, so resolving only after delivery sends exactly one.
  """
  use Oban.Worker, queue: :observability, unique: [period: 60]

  require Ash.Query

  @impl Oban.Worker
  def perform(_job), do: sweep(DateTime.utc_now())

  @doc false
  # Resolves at `now` every notice whose notification has gone out.
  @spec sweep(DateTime.t()) :: :ok
  def sweep(now) do
    notices = Lagrange.Observability.firing_notices!(authorize?: false)
    delivered = delivered(Enum.map(notices, & &1.transition_key))

    for alert <- notices, MapSet.member?(delivered, alert.transition_key) do
      Lagrange.Observability.resolve_alert!(alert, %{resolved_at: now}, authorize?: false)
    end

    :ok
  end

  defp delivered([]), do: MapSet.new()

  defp delivered(keys) do
    Lagrange.Outbox.Run
    |> Ash.Query.filter(effect == "notify_operators" and state == :done and key in ^keys)
    |> Ash.Query.select([:key])
    |> Ash.read!(authorize?: false)
    |> MapSet.new(& &1.key)
  end
end
