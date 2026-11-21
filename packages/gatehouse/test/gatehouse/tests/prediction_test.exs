defmodule Gatehouse.Tests.PredictionTest do
  @moduledoc """
  Each lane's prediction is checked against its run: a directory's next
  prediction is scaled by its measured ratio, a file with no row is
  predicted from its test count, and a miss past the factor is named
  (`testing/FR-1244`, design D5).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1244: a lane's predicted time follows what its directory measured,
  # and a lane that misses by more than the factor is named with the files that had no row

  alias Gatehouse.Tests.{Lanes, Prediction, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"a", "a", [], []}, {"b", "b", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  @settings """
  [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "prediction-test-passes",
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

  defp selection(files) do
    %{tests: files, machine_global: MapSet.new(), ranks: %{}, run: nil}
  end

  defp predicted_lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | predicted_lines()]
    after
      0 -> []
    end
    |> Enum.filter(&(&1 =~ ~r/files, predicted/))
  end

  @tag scenario: "testing/FR-1244/S1"
  test "a miss past the factor is named with both times and the files without a row" do
    lane = %{
      name: "gatehouse-r4",
      predicted_ms: 154_000,
      actual_ms: 600_000,
      missing: ["test/new_a_test.exs", "test/new_b_test.exs"]
    }

    assert [line] = Prediction.misses([lane], 2)
    assert line =~ "gatehouse-r4"
    assert line =~ "154 s"
    assert line =~ "600 s"
    assert line =~ "test/new_a_test.exs"
    assert line =~ "test/new_b_test.exs"

    # Within the factor either way: nothing named.
    assert Prediction.misses([%{lane | actual_ms: 300_000}], 2) == []
    assert Prediction.misses([%{lane | actual_ms: 80_000}], 2) == []
    assert [_below] = Prediction.misses([%{lane | actual_ms: 70_000}], 2)
  end

  # The step's lanes record their rows and the step names a miss: a lane
  # predicted at 154 s whose stub ends at once, in a runner BEAM of its own.
  @runner """
  Application.ensure_all_started(:mix)

  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :partitioned
  end

  Process.register(
    Gatehouse.Tests.Lanes.slot_pool(units: 2, free: fn -> nil end),
    :gatehouse_lane_slots
  )

  [path] = System.argv()
  {lanes, plan} = path |> File.read!() |> :erlang.binary_to_term()
  Process.put(:gatehouse_queue_plan, plan)
  Gatehouse.Tests.Lanes.run(lanes, nil, root: File.cwd!(), table: Table, compile: false)
  """

  @stub """
  #!/bin/sh
  exit 0
  """

  @tag timeout: 120_000
  @tag scenario: "testing/FR-1244/S1"
  test "the step records each lane's prediction row and names its miss", %{tmp_dir: tmp} do
    {root, store} = project!(tmp, %{"a/test/x_test.exs" => 1})
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @stub)
    File.chmod!(Path.join(bin, "mix"), 0o755)

    lanes = [{"a-r4", "a", ["test/x_test.exs"], [{"PATH", bin <> ":" <> System.get_env("PATH")}]}]

    plan = %{
      total_ms: 154_000,
      longest_ms: 154_000,
      lanes: %{
        "a-r4" => %{
          dir: "a",
          base_ms: 77_000,
          predicted_ms: 154_000,
          missing: ["test/x_test.exs"]
        }
      }
    }

    path = Path.join(tmp, "lanes.etf")
    File.write!(path, :erlang.term_to_binary({lanes, plan}))
    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(Gatehouse.Ports.free_block(5))},
      {"GATEHOUSE_MACHINE_SLOTS", "2"},
      {"XDG_STATE_HOME", tmp},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_MACHINE_SLOT", nil},
      {"GATEHOUSE_TEST_PASSES", nil},
      {"GATEHOUSE_KEEP_GOING", nil}
    ]

    {out, status} =
      System.cmd("elixir", code_path ++ ["-e", @runner, path],
        cd: root,
        env: env,
        stderr_to_stdout: true
      )

    assert status == 0, out
    assert out =~ ~r/a-r4: predicted 154 s, ran 0(\.\d)? s.*test\/x_test\.exs/, out

    assert [{77_000, 154_000, actual}] = Prediction.rows(store)["a"]
    assert actual < 10_000
  end

  @tag scenario: "testing/FR-1244/S2"
  test "a file with no row is predicted from its tests", %{tmp_dir: tmp} do
    {root, store} = project!(tmp, %{"a/test/new_test.exs" => 12, "b/test/fresh_test.exs" => 4})

    # The a directory's recorded tests take a median of 250 ms; the store's,
    # with a third directory's, a median of 1000 ms.
    Store.record_test_durations(store, "a/test/old_test.exs", %{
      "x" => 250,
      "y" => 250,
      "z" => 250
    })

    Store.record_test_durations(
      store,
      "c/test/other_test.exs",
      Map.new(1..5, &{"t#{&1}", 1000})
    )

    Lanes.affected_lanes(
      Table,
      root,
      selection(["a/test/new_test.exs", "b/test/fresh_test.exs"]),
      cap: 1
    )

    lines = predicted_lines()
    assert "  a: 1 files, predicted 3 s" in lines, inspect(lines)
    assert "  b: 1 files, predicted 4 s" in lines, inspect(lines)
  end

  @tag scenario: "testing/FR-1244/S3"
  test "a directory that runs slow is predicted slower next time", %{tmp_dir: tmp} do
    {root, store} = project!(tmp, %{"a/test/x_test.exs" => 3})

    # Median 100 s; its slowest 160 s keeps the cap of `testing/FR-1303`
    # (twice that) above the scaled 300 s.
    for ms <- [160_000, 100_000, 100_000],
        do: Store.record_duration(store, "a/test/x_test.exs", :plain, ms)

    for ratio <- [3, 3, 10, 3, 2],
        do: Prediction.record(store, "a", 100_000, 100_000, ratio * 100_000)

    Lanes.affected_lanes(Table, root, selection(["a/test/x_test.exs"]), cap: 1)

    assert "  a: 1 files, predicted 300 s" in predicted_lines()

    assert %{lanes: %{"a" => %{base_ms: 100_000, predicted_ms: 300_000, missing: []}}} =
             Process.get(:gatehouse_queue_plan)
  end

  @tag scenario: "testing/FR-1244/S4"
  test "the report gives each directory's accuracy", %{tmp_dir: tmp} do
    store = Path.join(tmp, "store/x-passes")

    # packages/a: four of five lanes within a factor of 2, ratios 0.8 to 3.
    for {predicted, actual} <- [{100, 80}, {100, 110}, {100, 150}, {100, 190}, {100, 300}],
        do:
          Prediction.record(
            store,
            "packages/a",
            predicted * 1000,
            predicted * 1000,
            actual * 1000
          )

    # packages/b: three lanes, all within.
    for actual <- [90, 100, 120],
        do: Prediction.record(store, "packages/b", 100_000, 100_000, actual * 1000)

    assert :ok ==
             Mix.Tasks.Gatehouse.Durations.run(["--predictions", "--root", tmp, "--store", store])

    assert_received {:mix_shell, :info, [line]}
    assert line =~ ~r/prediction factor 2/

    assert_received {:mix_shell, :info, [a]}
    assert a == "packages/a: 5 lanes, median ratio 1.5, 80% within the factor"

    assert_received {:mix_shell, :info, [b]}
    assert b == "packages/b: 3 lanes, median ratio 1.0, 100% within the factor"
  end

  @tag scenario: "testing/FR-1244/S4"
  test "an empty store reports no recorded lane", %{tmp_dir: tmp} do
    store = Path.join(tmp, "store/empty-passes")

    assert :ok ==
             Mix.Tasks.Gatehouse.Durations.run(["--predictions", "--root", tmp, "--store", store])

    assert_received {:mix_shell, :info, ["no lane prediction is recorded"]}
  end
end
