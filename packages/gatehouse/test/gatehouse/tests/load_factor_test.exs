defmodule Gatehouse.Tests.LoadFactorTest do
  @moduledoc """
  A recorded test time carries the load it ran under, and the store's
  typical time divides it out (`testing/FR-1361`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1361: a file recorded on a loaded host is remembered at its work

  alias Gatehouse.Config
  alias Gatehouse.Tests.{Recorder, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Runs `fun` as a host of 16 CPUs whose one-minute load is `load`.
  defp at_load(load, fun) do
    Config.with_scoped(:env, %{"GATEHOUSE_SEAT_CPUS" => "16"}, fn ->
      Config.with_scoped(:loadavg, load, fun)
    end)
  end

  defp record(store, file, tier, ms, load),
    do: at_load(load, fn -> Store.record_duration(store, file, tier, ms) end)

  @tag scenario: "testing/FR-1361/S1"
  test "a loaded sample counts at its work", %{tmp_dir: dir} do
    store = Path.join(dir, "passes")

    for {ms, load} <- [{100_000, 8}, {300_000, 48}, {110_000, 4}],
        do: record(store, "a_test.exs", :plain, ms, load)

    assert Store.durations(store, :plain) == %{"a_test.exs" => 100_000}

    assert [{"a_test.exs", [100_000, 100_000, 110_000]}] =
             store |> Store.samples(:plain) |> Enum.map(fn {k, v} -> {k, Enum.sort(v)} end)
  end

  @tag scenario: "testing/FR-1361/S2"
  test "old samples give way to the first factored one", %{tmp_dir: dir} do
    store = Path.join(dir, "passes")
    # Four samples written before the factor existed.
    for _ <- 1..4, do: Store.record_duration(store, "a_test.exs", :plain, 500_000, nil)
    assert Store.durations(store, :plain) == %{"a_test.exs" => 500_000}

    record(store, "a_test.exs", :plain, 120_000, 4)
    assert Store.durations(store, :plain) == %{"a_test.exs" => 120_000}
    assert Store.samples(store, :plain) == %{"a_test.exs" => [120_000]}
  end

  @tag scenario: "testing/FR-1361/S3"
  test "an unreadable load counts as no load", %{tmp_dir: dir} do
    store = Path.join(dir, "passes")
    nothing = Path.join(dir, "no-such-loadavg")

    Config.with_scoped(:loadavg, nothing, fn ->
      assert Store.load_factor() == 1.0
      Store.record_duration(store, "a_test.exs", :plain, 90_000)
    end)

    assert Store.durations(store, :plain) == %{"a_test.exs" => 90_000}
    assert Store.raw(store, :plain) == %{"a_test.exs" => [{90_000, 1.0}]}
  end

  @tag scenario: "testing/FR-1361/S1"
  test "a factor is the load over the CPUs and at least 1" do
    assert at_load(32, &Store.load_factor/0) == 2.0
    assert at_load(48, &Store.load_factor/0) == 3.0
    assert at_load(4, &Store.load_factor/0) == 1.0
  end

  @tag scenario: "testing/FR-1361/S1"
  test "the recorder writes the factor at a file's end", %{tmp_dir: dir} do
    store = Path.join(dir, "passes")
    run = Path.join(dir, "run.etf")
    file = Path.join(dir, "test/slow_test.exs")

    File.write!(
      run,
      :erlang.term_to_binary(%{
        root: dir,
        store: store,
        misses: Path.join(dir, "misses"),
        keys: %{}
      })
    )

    # The recorder reads the host through the process that started it.
    Config.put_scoped(:env, %{"GATEHOUSE_SEAT_CPUS" => "16"})
    Config.put_scoped(:loadavg, 32)
    {:ok, recorder} = GenServer.start_link(Recorder, run: run)

    test = %ExUnit.Test{name: :t, module: Slow, tags: %{file: file}, state: nil, time: 10}
    GenServer.cast(recorder, {:module_started, %ExUnit.TestModule{name: Slow, file: file}})
    GenServer.cast(recorder, {:test_finished, test})

    GenServer.cast(
      recorder,
      {:module_finished, %ExUnit.TestModule{name: Slow, file: file, state: nil, tests: [test]}}
    )

    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)

    assert [{_ms, 2.0}] = Store.raw(store, :plain)["test/slow_test.exs"]
  end
end
