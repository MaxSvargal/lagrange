defmodule Gatehouse.Tests.StartOverheadPlanTest do
  @moduledoc "`testing/FR-1563`: a test item's planned cost includes its directory's start overhead."
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.{Lanes, Settings, StartOverhead, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"pkg", "pkg", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  defp project!(tmp, count, extra \\ "") do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "overhead-plan-passes"#{extra}]]
    """)

    files = for n <- 1..count, do: "pkg/test/f#{n}_test.exs"

    for path <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))

      File.write!(
        Path.join(dir, path),
        ~s(defmodule T do\n  use ExUnit.Case\n  test "t" do\n    :ok\n  end\nend\n)
      )
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    {dir, Store.default(dir), files}
  end

  defp plan(root, store, files, cap) do
    for file <- files, do: Store.record_duration(store, file, :plain, 40_000)
    selection = %{tests: files, machine_global: MapSet.new(), ranks: %{}, run: nil}
    lanes = Lanes.affected_lanes(Table, root, selection, cap: cap)
    {lanes, Process.get(:gatehouse_queue_plan)}
  end

  defp overhead!(store, dir, ms),
    do: for(_ <- 1..5, do: Store.record_duration(store, dir, :boot, ms))

  @tag scenario: "testing/FR-1563/S1"
  test "S1: items whose overhead passes their tests merge", %{tmp_dir: tmp} do
    {root, store, files} = project!(tmp, 4)
    overhead!(store, "pkg", 60_000)

    assert StartOverhead.floor_ms(store, "pkg", Settings.get(root)) == 120_000

    {lanes, plan} = plan(root, store, files, 20)

    assert length(lanes) <= 2

    for {_name, check} <- plan.lanes,
        do: assert(check.planned_ms == check.predicted_ms + 60_000)
  end

  @tag scenario: "testing/FR-1563/S2"
  test "S2: the bound counts the overhead", %{tmp_dir: tmp} do
    {root, store, files} = project!(tmp, 20, ", merge_floor: 1")
    overhead!(store, "pkg", 60_000)

    {lanes, plan} = plan(root, store, files, 20)
    assert length(lanes) == 20

    predicted = plan.lanes |> Map.values() |> Enum.map(& &1.predicted_ms) |> Enum.sum()
    assert plan.total_ms == predicted + 20 * 60_000

    step = %{
      total_ms: plan.total_ms,
      longest_ms: plan.longest_ms,
      mean_lanes: 10,
      wall_ms: 230_000
    }

    assert {:ok, _line, data} = Lanes.wall_bound(step, 1.25)
    assert data["wall_bound_seconds"] >= div(round(plan.total_ms / 10 * 1.25), 1000)
  end

  @tag scenario: "testing/FR-1563/S3"
  test "S3: a directory with no record keeps its floor", %{tmp_dir: tmp} do
    {root, store, files} = project!(tmp, 2)
    settings = Settings.get(root)

    assert StartOverhead.floor_ms(store, "pkg", settings) == settings.item_floor[:seconds] * 1000

    {_lanes, plan} = plan(root, store, files, 20)

    for {_name, check} <- plan.lanes,
        do: assert(check.planned_ms == check.predicted_ms)
  end
end
