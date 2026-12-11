defmodule Gatehouse.Tests.UnrecordedItemTest do
  @moduledoc "An item whose files have no recorded time is not merged (`testing/FR-1605`)."
  use ExUnit.Case, async: true

  # protects: testing/FR-1605: a prediction built from the fallback alone never packs items into one BEAM

  alias Gatehouse.Tests.{ItemMerge, Lanes, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"ops", "ops", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  defp item(n, files, missing) do
    check = %{
      dir: "ops",
      kind: :plain,
      files: files,
      ranks: Map.new(files, &{&1, n}),
      base_ms: 6_000,
      missing: missing
    }

    {n, 6_000, {"ops-r#{n}", "ops", files, []}, check}
  end

  defp project!(tmp, files) do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "unrecorded-test-passes", merge_floor: 60]]
    """)

    for path <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))

      File.write!(
        Path.join(dir, path),
        ~s(defmodule T do\n  use ExUnit.Case\n  test "t" do\n    :ok\n  end\nend\n)
      )
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    {dir, Store.default(dir)}
  end

  defp plan(root, files, timed) do
    store = Store.default(root)
    for {file, ms} <- timed, do: Store.record_duration(store, file, :plain, ms)
    ranks = Map.new(Enum.with_index(files, 1), fn {file, rank} -> {file, rank} end)
    selection = %{tests: files, machine_global: MapSet.new(), ranks: ranks, run: nil}
    Lanes.affected_lanes(Table, root, selection, cap: 20)
  end

  defp printed do
    receive do
      {:mix_shell, :info, [line]} -> [line | printed()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1605/S1"
  test "S1: unrecorded items stay apart and the report counts them", %{tmp_dir: tmp} do
    items = for n <- 1..9, do: item(n, ["test/f#{n}_test.exs"], ["test/f#{n}_test.exs"])

    merged = ItemMerge.merge(items, fn "ops" -> 60_000 end)
    assert length(merged) == 9

    assert Enum.sort(Enum.map(merged, &elem(&1, 3).files)) ==
             Enum.sort(Enum.map(items, &elem(&1, 3).files))

    files = for n <- 1..9, do: "ops/test/f#{n}_test.exs"
    {root, _store} = project!(tmp, files)
    assert length(plan(root, files, [])) == 9
    assert "  9 unrecorded items left unmerged" in printed()
  end

  @tag scenario: "testing/FR-1605/S2"
  test "S2: recorded items still merge and print no unrecorded line", %{tmp_dir: tmp} do
    items = for n <- 1..3, do: item(n, ["test/f#{n}_test.exs"], [])

    assert [{1, 18_000, _lane, %{files: files}}] = ItemMerge.merge(items, fn "ops" -> 60_000 end)
    assert files == ["test/f1_test.exs", "test/f2_test.exs", "test/f3_test.exs"]

    files = for n <- 1..3, do: "ops/test/f#{n}_test.exs"
    {root, _store} = project!(tmp, files)
    assert [_one] = plan(root, files, Enum.map(files, &{&1, 6_000}))
    refute Enum.any?(printed(), &(&1 =~ "unrecorded items"))
  end

  @tag scenario: "testing/FR-1605/S3"
  test "S3: one recorded file makes an item mergeable" do
    alone =
      item(1, ["test/a_test.exs", "test/b_test.exs"], ["test/a_test.exs", "test/b_test.exs"])

    mixed = item(2, ["test/c_test.exs", "test/d_test.exs"], ["test/c_test.exs"])

    refute ItemMerge.unrecorded?(mixed)
    assert ItemMerge.unrecorded?(alone)

    merged = ItemMerge.merge([alone, mixed], fn "ops" -> 60_000 end)
    assert length(merged) == 2
    refute Enum.any?(merged, fn {_r, _ms, _lane, check} -> Map.get(check, :merged) end)
  end
end
