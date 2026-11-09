defmodule Gatehouse.Tests.DurationsTest do
  @moduledoc """
  Each test file's recorded wall time and the :machine_global lanes split by it
  (`Gatehouse.Tests.Recorder`, `Gatehouse.Tests.Store`, `Gatehouse.Tests.Affected.balanced/3`).
  """
  use ExUnit.Case, async: true
  # guards: prepush lane balance: :machine_global files split by their recorded wall time

  alias Gatehouse.Tests.{Affected, Recorder, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag subject: "Gatehouse.Tests.Store/duration-per-file-and-tier"
  test "a duration is the median of the last five per file and tier", %{tmp_dir: dir} do
    store = Path.join(dir, "axonn-test-passes")

    for ms <- [900, 60_000, 1200, 1000, 61_000, 1100],
        do: Store.record_duration(store, "apps/axonn/test/a_test.exs", :machine_global, ms)

    Store.record_duration(store, "apps/axonn/test/a_test.exs", :plain, 5)

    assert Store.durations(store, :machine_global) == %{"apps/axonn/test/a_test.exs" => 1200}
    assert Store.durations(store, :plain) == %{"apps/axonn/test/a_test.exs" => 5}
    assert Store.durations(Path.join(dir, "elsewhere/passes"), :plain) == %{}
  end

  @tag subject: "Gatehouse.Tests.Recorder/times-every-file-a-test-ran-in"
  test "the recorder times every file whose tests passed, machine_global ones too", %{
    tmp_dir: dir
  } do
    store = Path.join(dir, "axonn-test-passes")
    run = Path.join(dir, "run.etf")
    global = Path.join(dir, "apps/axonn/test/global_test.exs")
    plain = Path.join(dir, "apps/axonn/test/plain_test.exs")
    excluded = Path.join(dir, "apps/axonn/test/excluded_test.exs")

    File.write!(
      run,
      :erlang.term_to_binary(%{
        root: dir,
        store: store,
        misses: Path.join(dir, "misses"),
        keys: %{}
      })
    )

    {:ok, recorder} = GenServer.start_link(Recorder, run: run)

    for {module, file, tags, state} <- [
          {Global, global, %{machine_global: true}, nil},
          {Plain, plain, %{}, nil},
          {Failing, Path.join(dir, "apps/axonn/test/failing_test.exs"), %{}, {:failed, []}},
          {Excluded, excluded, %{}, {:excluded, "machine_global"}}
        ] do
      GenServer.cast(recorder, {:module_started, %ExUnit.TestModule{name: module, file: file}})

      GenServer.cast(
        recorder,
        {:test_finished,
         %ExUnit.Test{name: :t, module: module, tags: Map.put(tags, :file, file), state: state}}
      )

      GenServer.cast(recorder, {:module_finished, %ExUnit.TestModule{name: module, file: file}})
    end

    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)

    assert %{"apps/axonn/test/global_test.exs" => global_ms} =
             Store.durations(store, :machine_global)

    assert is_integer(global_ms) and global_ms >= 0
    assert Map.keys(Store.durations(store, :plain)) == ["apps/axonn/test/plain_test.exs"]
  end

  @tag subject: "Gatehouse.Tests.Recorder/whole-file-skip-is-no-pass"
  test "a file whose every test was excluded is recorded as a skip, never as a pass", %{
    tmp_dir: dir
  } do
    store = Path.join(dir, "axonn-test-passes")
    run = Path.join(dir, "run.etf")
    excluded = Path.join(dir, "apps/axonn/test/excluded_test.exs")
    mixed = Path.join(dir, "apps/axonn/test/mixed_test.exs")

    File.write!(
      run,
      :erlang.term_to_binary(%{
        root: dir,
        store: store,
        misses: Path.join(dir, "misses"),
        keys: %{excluded => "excluded-key", mixed => "mixed-key"}
      })
    )

    {:ok, recorder} = GenServer.start_link(Recorder, run: run)

    for {file, state} <- [
          {excluded, {:excluded, "integration_cli"}},
          {excluded, {:skipped, "skip"}},
          {mixed, {:excluded, "integration_cli"}},
          {mixed, nil}
        ] do
      GenServer.cast(
        recorder,
        {:test_finished, %ExUnit.Test{name: :t, module: M, tags: %{file: file}, state: state}}
      )
    end

    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)

    assert Store.skipped?(store, "excluded-key")
    refute Store.passed?(store, "excluded-key")
    assert Store.passed?(store, "mixed-key")
    refute Store.skipped?(store, "mixed-key")
  end

  @tag scenario: "testing/FR-003/S5"
  test "a machine_global pass is recorded, a mixed file's once both lanes passed", %{
    tmp_dir: dir
  } do
    store = Path.join(dir, "axonn-test-passes")
    run = Path.join(dir, "run.etf")
    global = Path.join(dir, "apps/axonn/test/global_test.exs")
    mixed = Path.join(dir, "apps/axonn/test/mixed_test.exs")

    File.write!(
      run,
      :erlang.term_to_binary(%{
        root: dir,
        store: store,
        misses: Path.join(dir, "misses"),
        keys: %{global => "global-key", mixed => "mixed-key"}
      })
    )

    lane = fn events ->
      {:ok, recorder} = GenServer.start_link(Recorder, run: run)

      for {file, tags, state} <- events do
        GenServer.cast(
          recorder,
          {:test_finished,
           %ExUnit.Test{name: :t, module: M, tags: Map.put(tags, :file, file), state: state}}
        )
      end

      GenServer.cast(recorder, {:suite_finished, %{}})
      GenServer.stop(recorder)
    end

    lane.([
      {mixed, %{}, nil},
      {mixed, %{machine_global: true}, {:excluded, "machine_global"}}
    ])

    refute Store.passed?(store, "mixed-key")

    lane.([
      {global, %{machine_global: true}, nil},
      {mixed, %{}, {:excluded, "machine_global"}},
      {mixed, %{machine_global: true}, nil}
    ])

    assert Store.passed?(store, "global-key")
    assert Store.passed?(store, "mixed-key")
  end

  @tag subject: "Gatehouse.Tests.Affected/async-file-over-its-cases"
  test "an async file weighs its time over the lane's cases, a serial one its whole time", %{
    tmp_dir: dir
  } do
    File.write!(Path.join(dir, "async_test.exs"), "use ExUnit.Case, async: true\n")
    File.write!(Path.join(dir, "serial_test.exs"), "use ExUnit.Case\n")
    durations = %{"async_test.exs" => 8000, "serial_test.exs" => 8000, "other.exs" => 1}

    assert Affected.async_weighted(durations, ~w(async_test.exs serial_test.exs), dir, 4) ==
             %{"async_test.exs" => 2000, "serial_test.exs" => 8000, "other.exs" => 1}
  end

  @tag subject: "Gatehouse.Tests.Affected/longest-first-to-lightest-lane"
  test "the longest files go first, each to the lane with the least predicted time" do
    durations = %{"a" => 9000, "b" => 7000, "c" => 6000, "d" => 5000, "e" => 4000}

    assert Affected.balanced(~w(a b c d e), durations, 2) == [
             {14_000, ~w(a d)},
             {17_000, ~w(b c e)}
           ]
  end

  @tag subject: "Gatehouse.Tests.Affected/untimed-file-counts-as-median"
  test "a file never timed counts as the median of the recorded ones" do
    durations = %{"a" => 9000, "b" => 3000, "c" => 1000}

    assert Affected.balanced(~w(a b c new), durations, 2) == [
             {9000, ~w(a)},
             {7000, ~w(b c new)}
           ]
  end

  @tag subject: "Gatehouse.Tests.Affected/recorded-lane-time-orders-lanes"
  test "a lane's recorded wall time orders it when its file set ran before", %{tmp_dir: dir} do
    store = Path.join(dir, "axonn-test-passes")
    a = {"axonn-1of2", "apps/axonn", ["--max-cases", "4", "test/a_test.exs"], []}
    b = {"axonn-2of2", "apps/axonn", ~w(--max-cases 4 test/c_test.exs test/b_test.exs), []}
    predicted = [{9000, a}, {7000, b}]

    assert Affected.longest_first(predicted, Store.durations(store, :lane)) == [a, b]

    key = Affected.lane_key("apps/axonn", ~w(test/b_test.exs --max-cases 8 test/c_test.exs))
    Store.record_duration(store, key, :lane, 12_000)

    assert Affected.longest_first(predicted, Store.durations(store, :lane)) == [b, a]

    refute Affected.lane_key("apps/other", ["test/a_test.exs"]) ==
             Affected.lane_key("apps/axonn", ["test/a_test.exs"])
  end
end
