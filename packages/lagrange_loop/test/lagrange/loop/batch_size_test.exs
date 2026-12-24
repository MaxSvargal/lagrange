defmodule Lagrange.Loop.BatchSizeTest do
  # protects: a task's size is its peak less the session's context when it
  # started, the first call's context for a session's first task, so the
  # budget test admits a second task (coding-loop/FR-052); a function
  # reference in backticks is no path of a write set (coding-loop/FR-051,
  # coding-loop/FR-347).
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.Tasks
  alias Lagrange.Loop.Batch

  @budget 220_000

  # {first call's context, start peak, peak after the task, size, the next task's budget test}
  @sizes [
    {60_000, 0, 140_000, 80_000, nil},
    {30_000, 0, 150_000, 120_000,
     "peak 150000 plus the estimate 120000 exceeds the soft share 220000"},
    {60_000, 140_000, 190_000, 50_000,
     "peak 190000 plus the estimate 50000 exceeds the soft share 220000"},
    {nil, 0, 100_000, 100_000, nil},
    {41_000, 0, 41_000, 0, nil}
  ]

  test "a task's size leaves out the session's start, and the budget admits by it" do
    for {start, start_peak, peak, size, verdict} <- @sizes do
      assert Batch.size(peak, start_peak, start) == size, inspect({start, start_peak, peak})
      assert Batch.over_budget(peak, size, @budget) == verdict, inspect({start, peak, size})
    end
  end

  # {the task's {tokens:}, the session's closed sizes, the product's closed sizes, the estimate}
  @estimates [
    {50_000, [90_000], [70_000], 50_000},
    {nil, [90_000, 30_000], [70_000], 60_000},
    {nil, [], [70_000, 50_000], 60_000},
    {nil, [], [], 80_000}
  ]

  test "a task's estimate is its tokens, else the session's mean, else the product's, else the static figure" do
    for {tokens, sizes, history, estimate} <- @estimates do
      assert Batch.estimate(%{estimate: tokens}, sizes, history) == estimate
    end
  end

  @a "4.2 `after_accept/1`, `FR-003/S1` in `production/report_accept_test.exs` and `production/stock_property_test.exs`"
  @b "4.3 `production_volume/2` and `capacity_remaining/3`, `FR-004/S1` in `production/volume_test.exs` and `volume_property_test.exs`"

  test "function references and short scenario ids do not split a batch" do
    [a, b] = for text <- [@a, @b], do: %{id: text, paths: Tasks.paths(text), apps: []}

    assert a.paths == ["production/report_accept_test.exs", "production/stock_property_test.exs"]
    assert b.paths == ["production/volume_test.exs", "volume_property_test.exs"]
    assert Batch.affinity(Batch.new(a, "opus", :line), b) == 1.0
    assert Batch.refusal(Batch.new(a, "opus", :line), b, "opus", :line, nil) == nil
  end
end
