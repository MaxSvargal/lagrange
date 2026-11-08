defmodule Lagrange.Engine.ApiSignalTest do
  @moduledoc "`engine/FR-574`: the engine publishes one signal per entry, no second one."
  # protects: engine/FR-574/S2 - api.snapshot holds Flow.signal/4 and
  # Port.AgentRuns.signal/4 as its only public functions named signal.
  use ExUnit.Case, async: true

  @snapshot Path.expand("../../../api.snapshot", __DIR__)

  @tag scenario: "engine/FR-574/S2"
  test "the snapshot's only public signal functions are the two entries" do
    signals =
      @snapshot
      |> File.read!()
      |> String.split("\n")
      |> Enum.filter(&(&1 =~ ~r/\Afun \S+\.signal\/\d+\z/))

    assert Enum.sort(signals) == [
             "fun Lagrange.Engine.Flow.signal/4",
             "fun Lagrange.Engine.Port.AgentRuns.signal/4"
           ]
  end
end
