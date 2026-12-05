defmodule Gatehouse.Tests.WallFloorTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  test "a step under a minute is never over its wall bound" do
    step = %{total_ms: 16_000, longest_ms: 11_000, mean_lanes: 0.7, wall_ms: 26_000}
    assert {:ok, _line, %{"wall_bound_seconds" => 60}} = Lanes.wall_bound(step, 1.25)
  end

  test "a long step over its bound still warns" do
    step = %{total_ms: 400_000, longest_ms: 100_000, mean_lanes: 1.0, wall_ms: 900_000}
    assert {:warned, _line, %{"wall_bound_seconds" => 500}} = Lanes.wall_bound(step, 1.25)
  end
end
