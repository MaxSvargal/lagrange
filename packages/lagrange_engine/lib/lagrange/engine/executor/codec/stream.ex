defmodule Lagrange.Engine.Executor.Codec.Stream do
  @moduledoc """
  The model harness's reply as its stream lines, NDJSON, played back through
  `Lagrange.Engine.Executor.Recording.play/2` (`agents/FR-420`).
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Engine.Executor.Codec

  alias Lagrange.Engine.Executor.Recording
  alias Lagrange.Engine.Roles.Model.Harness.Wire

  @impl true
  def encode({:ok, %{events: events}}) when is_list(events) and events != [],
    do: {:ok, Enum.map(events, &(&1 |> Wire.raw() |> Jason.encode!()))}

  def encode(_unreplayable), do: :skip

  @impl true
  def decode(lines), do: Recording.play(lines)
end
