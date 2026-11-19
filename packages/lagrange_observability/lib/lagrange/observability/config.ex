defmodule Lagrange.Observability.Config do
  @moduledoc """
  The observability settings under `config :lagrange_observability,
  Lagrange.Observability` (`observability/FR-017`, `FR-021`): the days a raw
  batch is kept and the PubSub kept records are published on.
  """
  @moduledoc tier: :internal

  @doc "Days a raw batch is kept, `raw_retention_days:`, 7 by default."
  @spec raw_retention_days() :: pos_integer()
  def raw_retention_days, do: get(:raw_retention_days, 7)

  @doc "The host app's PubSub, `pubsub:`, else the engine's."
  @spec pubsub() :: atom()
  def pubsub, do: get(:pubsub) || Lagrange.Engine.Config.pubsub()

  defp get(key, default \\ nil),
    do:
      Keyword.get(
        Lagrange.Config.get_env(:lagrange_observability, Lagrange.Observability, []),
        key,
        default
      )
end
