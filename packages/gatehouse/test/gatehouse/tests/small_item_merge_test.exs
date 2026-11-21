defmodule Gatehouse.Tests.SmallItemMergeTest do
  @moduledoc """
  Small items of one directory run in one BEAM, and what must not merge
  stays apart (`testing/FR-1331`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1331: items of one directory, kind and environment below the floor
  # merge across ranks, start at their lowest rank and never grow past the floor

  alias Gatehouse.Tests.{Lanes, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"ops", "ops", [], []}, {"pkg", "pkg", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  defp project!(tmp, files, floor) do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "merge-test-passes", merge_floor: #{floor}]]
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

  defp lanes(root, store, timed, ranks, machine_global \\ []) do
    for {file, ms} <- timed, do: Store.record_duration(store, file, :plain, ms)

    selection = %{
      tests: Enum.map(timed, &elem(&1, 0)),
      machine_global: MapSet.new(machine_global),
      ranks: ranks,
      run: nil
    }

    Lanes.affected_lanes(Table, root, selection, cap: 20)
  end

  defp tests_of({_name, _dir, args, _env}),
    do: Enum.filter(args, &String.ends_with?(&1, "_test.exs"))

  @tag scenario: "testing/FR-1331/S1"
  test "S1: three ranks of one directory become one item", %{tmp_dir: tmp} do
    files = for n <- 1..3, do: "ops/test/f#{n}_test.exs"
    {root, store} = project!(tmp, files, 30)
    ranks = Map.new(Enum.with_index(files, 1), fn {file, rank} -> {file, rank} end)

    assert [lane] = lanes(root, store, Enum.map(files, &{&1, 4_000}), ranks)
    assert tests_of(lane) == ["test/f1_test.exs", "test/f2_test.exs", "test/f3_test.exs"]
  end

  @tag scenario: "testing/FR-1331/S3"
  test "S3: what must not merge stays apart", %{tmp_dir: tmp} do
    files = [
      "ops/test/global_test.exs",
      "ops/test/small_test.exs",
      "ops/test/big_test.exs",
      "pkg/test/small_test.exs"
    ]

    {root, store} = project!(tmp, files, 30)
    ranks = Map.new(Enum.with_index(files, 1), fn {file, rank} -> {file, rank} end)
    timed = Enum.zip(files, [2_000, 2_000, 40_000, 2_000])

    lanes = lanes(root, store, timed, ranks, ["ops/test/global_test.exs"])

    assert length(lanes) == 4, inspect(lanes)
    assert Enum.all?(lanes, &(length(tests_of(&1)) == 1))
  end

  @tag scenario: "testing/FR-1331/S4"
  test "S4: a merge never lifts an item over the floor", %{tmp_dir: tmp} do
    files = for n <- 1..5, do: "ops/test/f#{n}_test.exs"
    {root, store} = project!(tmp, files, 30)
    ranks = Map.new(Enum.with_index(files, 1), fn {file, rank} -> {file, rank} end)

    lanes = lanes(root, store, Enum.map(files, &{&1, 12_000}), ranks)

    assert length(lanes) == 3

    assert lanes |> Enum.flat_map(&tests_of/1) |> Enum.sort() ==
             files |> Enum.map(&String.replace_prefix(&1, "ops/", "")) |> Enum.sort()

    assert Enum.all?(lanes, &(length(tests_of(&1)) <= 2))
  end

  @tag scenario: "testing/FR-1331/S5"
  test "S5: an earlier red still comes first", %{tmp_dir: tmp} do
    files = ["ops/test/a_test.exs", "ops/test/b_test.exs", "ops/test/c_test.exs"]
    {root, store} = project!(tmp, files, 30)
    ranks = %{"ops/test/a_test.exs" => 0, "ops/test/b_test.exs" => 4, "ops/test/c_test.exs" => 2}

    timed = [
      {"ops/test/a_test.exs", 2_000},
      {"ops/test/b_test.exs", 2_000},
      {"ops/test/c_test.exs", 40_000}
    ]

    assert [first, second] = lanes(root, store, timed, ranks)
    assert tests_of(first) == ["test/a_test.exs", "test/b_test.exs"]
    assert tests_of(second) == ["test/c_test.exs"]
  end

  @tag scenario: "testing/FR-1331/S2"
  test "S2: a failure names its own rank", %{tmp_dir: tmp} do
    files = for n <- 1..3, do: "ops/test/f#{n}_test.exs"
    {root, store} = project!(tmp, files, 30)
    ranks = Map.new(Enum.with_index(files, 1), fn {file, rank} -> {file, rank} end)

    assert [{name, _dir, _args, _env}] = lanes(root, store, Enum.map(files, &{&1, 4_000}), ranks)

    assert Lanes.failure_label("test/f3_test.exs:7", name) ==
             "test/f3_test.exs:7 (#{name}, rank 3)"

    assert Lanes.failure_label("test/f1_test.exs:2", name) ==
             "test/f1_test.exs:2 (#{name}, rank 1)"

    assert Lanes.failure_label("test/f3_test.exs:7", "other") == "test/f3_test.exs:7 (other)"
  end
end
