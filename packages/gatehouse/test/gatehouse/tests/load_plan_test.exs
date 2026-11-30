defmodule Gatehouse.Tests.LoadPlanTest do
  @moduledoc """
  A step prints its plan at the load it starts under, and a lane that ran
  slow on a loaded host is no prediction miss (`testing/FR-1362`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1362: the printed wall time and the prediction check read the host's load

  alias Gatehouse.Config
  alias Gatehouse.Tests.{Lanes, Prediction, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"a", "a", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  @settings """
  [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "plan-test-passes"]]
  """

  defp project!(tmp) do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(Path.join(dir, "a/test"))
    File.write!(Path.join(dir, ".gatehouse.exs"), @settings)
    File.write!(Path.join(dir, "a/test/big_test.exs"), "defmodule T do\nend\n")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    Store.record_duration(Store.default(dir), "a/test/big_test.exs", :plain, 400_000, 1.0)
    dir
  end

  defp lines(acc \\ []) do
    receive do
      {:mix_shell, :info, [line]} -> lines([line | acc])
    after
      0 -> acc
    end
  end

  defp host(load, fun) do
    Config.with_scoped(:env, %{"GATEHOUSE_SEAT_CPUS" => "16"}, fn ->
      Config.with_scoped(:loadavg, load, fun)
    end)
  end

  defp plan(root, load) do
    selection = %{
      tests: ["a/test/big_test.exs"],
      machine_global: MapSet.new(),
      ranks: %{},
      run: nil
    }

    host(load, fn -> Lanes.affected_lanes(Table, root, selection, cap: 4) end)
    {Process.get(:gatehouse_queue_plan), lines()}
  end

  @tag scenario: "testing/FR-1362/S1"
  test "the start line names the factor", %{tmp_dir: tmp} do
    {plan, lines} = plan(project!(tmp), 40)

    assert Enum.any?(
             lines,
             &(&1 =~ "about 1000 s of wall time on 4 lanes (given) at load factor 2.5")
           )

    # The queue and the bound's inputs stay at typical times; the bound scales them.
    assert plan.longest_ms == 400_000
    assert plan.load_factor == 2.5
  end

  @tag scenario: "testing/FR-1362/S1"
  test "an idle host prints the line as it was", %{tmp_dir: tmp} do
    {_plan, lines} = plan(project!(tmp), 3)
    assert Enum.any?(lines, &(&1 =~ ~r/about 400 s of wall time on 4 lanes \(given\)$/))
  end

  @tag scenario: "testing/FR-1362/S1"
  test "the wall bound scales with the factor" do
    step = %{total_ms: 400_000, longest_ms: 400_000, mean_lanes: 1.0, wall_ms: 900_000}
    assert {:warned, _line, %{"wall_bound_seconds" => 500}} = Lanes.wall_bound(step, 1.25)

    assert {:ok, _line, %{"wall_bound_seconds" => 1250}} =
             Lanes.wall_bound(Map.put(step, :load_factor, 2.5), 1.25)
  end

  @tag scenario: "testing/FR-1362/S2"
  test "a slow lane on a loaded host is not a miss", %{tmp_dir: tmp} do
    store = Path.join(tmp, "passes")
    check = %{dir: "a", base_ms: 100_000, predicted_ms: 100_000, missing: []}

    assert [] = Lanes.prediction_lines(store, %{"a-1" => check}, [{"a-1", 300_000, 3.0}], 2)
    assert [{100_000, 100_000, 100_000}] = Prediction.rows(store)["a"]
    assert Prediction.ratio(Prediction.rows(store)["a"]) == 1.0

    assert [line] = Lanes.prediction_lines(store, %{"a-1" => check}, [{"a-1", 300_000, 1.0}], 2)
    assert line =~ "prediction miss: a-1: predicted 100 s, ran 300 s"
  end
end
