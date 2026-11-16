defmodule Gatehouse.Tests.FlakeRateTest do
  # protects: a test is flaky by its flake events and weekly run counts inside the window, and the recorder counts each test's runs per week (testing/FR-1085)
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Events
  alias Gatehouse.Tests.{Flake, FlakeRate, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @today ~D[2026-11-06]

  defp suite(name) do
    """
    defmodule #{String.upcase(name)}Test do
      use ExUnit.Case, async: true

      test "#{name} flips" do
        assert true
      end
    end
    """
  end

  defp flake!(dir, test, days_ago) do
    at = DateTime.new!(Date.add(@today, -days_ago), ~T[12:00:00], "Etc/UTC")
    :ok = Events.append(dir, "flake", %{"test" => test}, source: "recorder", at: at, test: false)
  end

  @tag subject: "testing/FR-1085/S1"
  test "threshold and window: a is flaky, b is not", %{tmp_dir: dir} do
    repo!(dir, %{
      "app/mix.exs" => "",
      "app/test/a_test.exs" => suite("a"),
      "app/test/b_test.exs" => suite("b")
    })

    app = Path.join(dir, "app")
    a = Flake.key(app, "test/a_test.exs", "test a flips")
    b = Flake.key(app, "test/b_test.exs", "test b flips")

    FlakeRate.record_runs(Store.default(dir), %{a => 40, b => 500}, Date.add(@today, -2))
    for days <- [3, 10], do: flake!(dir, a, days)
    for days <- [5, 40], do: flake!(dir, b, days)

    assert [%{test: ^a, events: 2, runs: 40}] = FlakeRate.main(dir, [], @today)

    assert_received {:mix_shell, :info, ["flake: " <> line]}
    assert line =~ a
    assert line =~ "a flips"
    refute_received {:mix_shell, :info, ["flake: " <> _]}
  end

  test "the recorder counts each test that ran, once per run, in its week", %{tmp_dir: dir} do
    store = Path.join(dir, "shop-test-passes")
    run = Path.join(dir, "run.etf")
    file = Path.join(dir, "test/shop_test.exs")
    info = %{root: dir, store: store, misses: Path.join(dir, "misses"), keys: %{}}
    File.write!(run, :erlang.term_to_binary(info))

    outcomes = [{:"test one", nil}, {:"test two", {:failed, []}}, {:"test three", {:skipped, ""}}]

    for _run <- 1..2 do
      {:ok, recorder} = GenServer.start_link(Gatehouse.Tests.Recorder, run: run)

      for {name, state} <- outcomes do
        test = %ExUnit.Test{name: name, module: Shop, tags: %{file: file}, state: state, time: 1}
        GenServer.cast(recorder, {:test_finished, test})
      end

      GenServer.cast(recorder, {:suite_finished, %{}})
      GenServer.stop(recorder)
    end

    assert FlakeRate.runs(store, Date.utc_today()) == %{
             Flake.key(dir, file, :"test one") => 2,
             Flake.key(dir, file, :"test two") => 2
           }
  end

  @tag subject: "testing/FR-1085/S1"
  test "a key whose path is hashed still prints its test's name", %{tmp_dir: dir} do
    path = "test/promoted/a_change_whose_name_is_long/a_scenario_whose_name_is_long_too_test.exs"
    repo!(dir, %{"app/mix.exs" => "", ("app/" <> path) => suite("long")})

    app = Path.join(dir, "app")
    key = Flake.key(app, path, "test long flips")
    assert key =~ ~r/\Aapp\/~[0-9a-f]{12}:[0-9a-f]{12}\z/

    for days <- [3, 10], do: flake!(dir, key, days)

    assert [%{test: ^key, events: 2}] = FlakeRate.main(dir, [], @today)
    assert_received {:mix_shell, :info, ["flake: " <> line]}
    assert line =~ "long flips"
  end
end
