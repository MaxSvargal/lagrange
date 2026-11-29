defmodule Gatehouse.Tests.PredictionBoundTest do
  @moduledoc """
  A file's prediction is bounded by what was recorded: its slowest recorded
  time times the factor, or its directory's slowest file's when it has none;
  the ratio counts only lanes predicted at or above the floor; a test under
  1 ms counts as 1 ms (`testing/FR-1303`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1303: no file or item is predicted above twice what it, or its
  # directory, was recorded at, and a file that has tests is never predicted at zero

  alias Gatehouse.Tests.{Lanes, Prediction, Store}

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

  @settings """
  [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "bound-test-passes",
   targets: [prediction_factor: 2]]]
  """

  # A git project under `tmp` holding `files` (root-relative path => test
  # count), its store empty.
  defp project!(tmp, files) do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, ".gatehouse.exs"), @settings)

    for {path, tests} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      body = Enum.map_join(1..tests//1, "\n", &~s(  test "t#{&1}" do\n    :ok\n  end))
      File.write!(Path.join(dir, path), "defmodule T do\n  use ExUnit.Case\n#{body}\nend\n")
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    {dir, Store.default(dir)}
  end

  defp predicted(root, file) do
    selection = %{tests: [file], machine_global: MapSet.new(), ranks: %{}, run: nil}
    Lanes.affected_lanes(Table, root, selection, cap: 1)
    %{lanes: %{"ops" => check}, longest_ms: longest} = Process.get(:gatehouse_queue_plan)
    {check.predicted_ms, longest}
  end

  @tag scenario: "testing/FR-1303/S1"
  test "the measured runaway is capped", %{tmp_dir: tmp} do
    {root, store} = project!(tmp, %{"ops/test/test_kit_build_test.exs" => 3})

    for ms <- [407_000, 370_000, 395_000, 388_000, 401_000],
        do: Store.record_duration(store, "ops/test/test_kit_build_test.exs", :plain, ms)

    # Single-file lanes of ops rank 3: files' predictions of 5 ms to 40 ms,
    # each lane's start about 1.7 s (run e0c8f1dd).
    for {base, actual} <- [{5, 1_690}, {12, 1_710}, {20, 1_700}, {36, 1_677}, {40, 1_720}],
        do: Prediction.record(store, "ops", base, base * 1000, actual)

    assert Prediction.ratio(Prediction.rows(store)["ops"], 20_000) == 1.0

    {file, item} = predicted(root, "ops/test/test_kit_build_test.exs")
    assert file == 395_000
    assert item <= 814_000
  end

  @tag scenario: "testing/FR-1303/S2"
  test "the cap holds against a large ratio", %{tmp_dir: tmp} do
    {root, store} = project!(tmp, %{"ops/test/x_test.exs" => 3})

    for ms <- [10_000, 8_000, 9_000],
        do: Store.record_duration(store, "ops/test/x_test.exs", :plain, ms)

    for _ <- 1..5, do: Prediction.record(store, "ops", 20_000, 20_000, 1_000_000)

    assert Prediction.ratio(Prediction.rows(store)["ops"], 20_000) == 50.0
    assert {20_000, _item} = predicted(root, "ops/test/x_test.exs")
  end

  @tag scenario: "testing/FR-1303/S3"
  test "a file with no row is capped by its directory", %{tmp_dir: tmp} do
    {root, store} = project!(tmp, %{"ops/test/new_test.exs" => 400})

    Store.record_test_durations(store, "ops/test/old_test.exs", Map.new(1..5, &{"t#{&1}", 50}))
    Store.record_duration(store, "ops/test/old_test.exs", :plain, 8_000)
    Store.record_duration(store, "ops/test/other_test.exs", :plain, 3_000)

    assert {16_000, _item} = predicted(root, "ops/test/new_test.exs")
  end

  @tag scenario: "testing/FR-1303/S4"
  test "tests under a millisecond are not free", %{tmp_dir: tmp} do
    {root, store} = project!(tmp, %{"ops/test/fresh_test.exs" => 30})

    Store.record_test_durations(store, "ops/test/quick_test.exs", Map.new(1..9, &{"t#{&1}", 0}))

    assert {30, _item} = predicted(root, "ops/test/fresh_test.exs")
  end
end
