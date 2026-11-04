defmodule Lagrange.Engine.EventCatalogue do
  @moduledoc """
  The engine's outward event types and the run events that carry them
  (`webhooks/FR-002`), published through the `engine do event_sinks ... end` of the
  product's definition. A suite's `:event_sinks` key replaces them for that suite.
  """
  @moduledoc tier: :public

  @spec event_types() :: [String.t()]
  def event_types, do: ~w(run.completed run.failed gate.opened gate.decided artifact.recorded)

  @doc "The outward type and data of a run event, or `nil` when it has none."
  @spec outward(map()) :: {String.t(), map()} | nil
  def outward(%{kind: :terminal, payload: payload} = event) do
    case state(payload) do
      "completed" -> {"run.completed", data(event)}
      "failed" -> {"run.failed", data(event)}
      _other -> nil
    end
  end

  def outward(%{kind: :gate_opened} = event), do: {"gate.opened", data(event)}
  def outward(%{kind: :gate_decided} = event), do: {"gate.decided", data(event)}
  def outward(%{kind: :artifact_recorded} = event), do: {"artifact.recorded", data(event)}
  def outward(_event), do: nil

  @doc "Hands an outward event to every configured sink, inside the caller's transaction."
  @spec publish(map()) :: :ok | {:error, term()}
  def publish(%{tenant_id: tenant_id} = event) when is_binary(tenant_id) do
    case outward(event) do
      nil ->
        :ok

      {type, data} ->
        Enum.reduce_while(sinks(), :ok, fn sink, :ok ->
          case sink.publish(tenant_id, type, data) do
            {:ok, _} -> {:cont, :ok}
            :ok -> {:cont, :ok}
            {:error, reason} -> {:halt, {:error, reason}}
          end
        end)
    end
  end

  def publish(_event), do: :ok

  defp state(payload), do: to_string(payload[:state] || payload["state"])

  defp data(event) do
    %{
      "run_id" => event.run_id,
      "stage_id" => event.stage_id,
      "occurred_at" => event.occurred_at,
      "detail" => event.payload
    }
  end

  defp sinks do
    :lagrange_engine
    |> Lagrange.Config.get_env(Lagrange.Engine, [])
    |> Keyword.get_lazy(:event_sinks, fn ->
      Lagrange.Config.product_fact([:engine], :event_sinks) || []
    end)
  end
end
