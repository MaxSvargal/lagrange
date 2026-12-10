defmodule Lagrange.Loop.Stand.WorldCoder do
  @moduledoc """
  The world's coder (`coding-loop/FR-307`): `Lagrange.Loop.Stand.ScriptedAgent`
  that also logs each turn to the world's `log:` as `%{changes:, spent:,
  prompt_bytes:}`, `spent` the input, cache-creation and output tokens its
  calls reported, each call counted once, and `prompt_bytes` the size of the
  prompt it received.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Loop.Agent

  alias Lagrange.Loop.Stand.ScriptedAgent

  @impl true
  def auth_status(opts), do: ScriptedAgent.auth_status(opts)

  @impl true
  def turn(request, opts) do
    {{log, changes}, opts} = Keyword.pop!(opts, :log)
    result = ScriptedAgent.turn(request, opts)

    with {:ok, turn} <- result do
      Elixir.Agent.update(
        log,
        &[
          %{
            changes: changes,
            spent: spent(turn.events),
            prompt_bytes: byte_size(request.prompt)
          }
          | &1
        ]
      )
    end

    result
  end

  defp spent(events) do
    for(
      %{"type" => "assistant", "message" => %{"id" => id, "usage" => u}} <- events,
      reduce: %{}
    ) do
      calls ->
        key =
          {id, u["input_tokens"], u["cache_creation_input_tokens"], u["cache_read_input_tokens"]}

        Map.put(
          calls,
          key,
          (u["input_tokens"] || 0) + (u["cache_creation_input_tokens"] || 0) +
            (u["output_tokens"] || 0)
        )
    end
    |> Map.values()
    |> Enum.sum()
  end
end
