defmodule Lagrange.Hosting.Routing.PacingSweepTest do
  # Sync: node_global -- the pacing table is the node's one named table, which reset/0 clears.
  use ExUnit.Case, async: false

  alias Lagrange.Hosting.Routing.Pacing

  @table Pacing.Table
  @window_ms :timer.minutes(2)

  setup do
    if :ets.whereis(@table) == :undefined, do: start_supervised!(Pacing)
    Pacing.reset()
    on_exit(&Pacing.reset/0)
  end

  defp window_days_ago(days),
    do: div(System.system_time(:millisecond) - :timer.hours(24 * days), @window_ms)

  @tag scenario: "routing/FR-059/S1"
  test "a seen hostname untouched for 101 days is swept and one touched now is kept" do
    :ets.insert(@table, {{:seen, "old.example"}, window_days_ago(101)})
    :ets.insert(@table, {{:seen, "stale-but-checked.example"}, window_days_ago(101)})
    Pacing.issued("new.example")

    assert Pacing.check("stale-but-checked.example") == :ok

    assert Pacing.sweep() == 1
    assert :ets.lookup(@table, {:seen, "old.example"}) == []
    assert [_] = :ets.lookup(@table, {:seen, "new.example"})
    assert [_] = :ets.lookup(@table, {:seen, "stale-but-checked.example"})
  end
end
