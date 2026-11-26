defmodule Gatehouse.Tests.PredictionOwnTimesTest do
  @moduledoc """
  A file with no duration row is predicted from its own recorded test times
  before the directory median, and a machine-global item reads the
  machine-global tier (`testing/FR-1511`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1511: a prediction reads the file's own times and the tier it runs in

  alias Gatehouse.Tests.{Lanes, Store}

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
  [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "own-test-passes"]]
  """

  defp project!(tmp, files) do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, ".gatehouse.exs"), @settings)

    for path <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), "defmodule T do\nend\n")
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    {dir, Store.default(dir)}
  end

  defp predicted(root, tests, machine_global \\ []) do
    selection = %{
      tests: tests,
      machine_global: MapSet.new(machine_global),
      ranks: %{},
      run: nil
    }

    Lanes.affected_lanes(Table, root, selection, cap: 4)

    receive_lines([])
    |> Enum.flat_map(
      &Regex.scan(~r/^  (\S+): \d+ files, predicted (\d+) s$/, &1, capture: :all_but_first)
    )
    |> Map.new(fn [name, seconds] -> {name, String.to_integer(seconds)} end)
  end

  defp receive_lines(acc) do
    receive do
      {:mix_shell, :info, [line]} -> receive_lines([line | acc])
    after
      0 -> acc
    end
  end

  @tag scenario: "testing/FR-1511/S1"
  test "per-test rows beat the median", %{tmp_dir: tmp} do
    files = ["a/test/known_test.exs", "a/test/other_test.exs", "a/test/new_test.exs"]
    {root, store} = project!(tmp, files)

    Store.record_duration(store, "a/test/known_test.exs", :plain, 1_000)
    Store.record_duration(store, "a/test/other_test.exs", :plain, 1_000)

    Store.record_test_durations(store, "a/test/new_test.exs", %{
      "test one" => 40_000,
      "test two" => 60_000
    })

    assert predicted(root, files) |> Map.values() |> Enum.sort() == [2, 100]
  end

  @tag scenario: "testing/FR-1511/S2"
  test "a machine-global item reads the machine-global tier", %{tmp_dir: tmp} do
    {root, store} = project!(tmp, ["a/test/global_test.exs"])
    Store.record_duration(store, "a/test/global_test.exs", :machine_global, 119_000)

    lines = predicted(root, ["a/test/global_test.exs"], ["a/test/global_test.exs"])
    assert lines["a-machine-global"] == 119
  end
end
