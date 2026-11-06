defmodule Gatehouse.Tests.RiskOrderTest do
  @moduledoc """
  Likely failures first (`testing/FR-1073`): the failure record by path in
  `Gatehouse.Tests.Store`, written and cleared by `Gatehouse.Tests.Recorder`.
  """
  use ExUnit.Case, async: true
  # protects: a gate's first lanes hold the files most likely to fail

  alias Gatehouse.Tests.{Recorder, Store}

  @moduletag :tmp_dir

  defp lane(dir, store, events) do
    run = Path.join(dir, "run-#{System.unique_integer([:positive])}.etf")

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

    for {file, tags, state} <- events do
      GenServer.cast(
        recorder,
        {:test_finished,
         %ExUnit.Test{
           name: :"t#{System.unique_integer([:positive])}",
           module: M,
           tags: Map.put(tags, :file, Path.join(dir, file)),
           state: state
         }}
      )
    end

    GenServer.cast(recorder, {:suite_finished, %{}})
    GenServer.stop(recorder)
  end

  @tag scenario: "testing/FR-1073/S2"
  test "a pass clears the failure record of the path", %{tmp_dir: dir} do
    store = Path.join(dir, "lagrange-test-passes")
    file = "apps/lagrange/test/a_test.exs"
    failed = {:failed, [{:error, %RuntimeError{}, []}]}

    lane(dir, store, [{file, %{}, nil}, {file, %{}, failed}])
    assert Store.failed?(store, file)
    refute Store.failed?(store, "apps/lagrange/test/b_test.exs")

    lane(dir, store, [{file, %{}, nil}])
    refute Store.failed?(store, file)
  end

  @tag subject: "Gatehouse.Tests.Store/failure-record-per-part"
  test "a split file's failed part stays recorded until that part passes", %{tmp_dir: dir} do
    store = Path.join(dir, "lagrange-test-passes")
    file = "apps/lagrange/test/mixed_test.exs"
    global = %{machine_global: true}

    lane(dir, store, [{file, global, {:failed, []}}, {file, %{}, {:excluded, "plain"}}])
    lane(dir, store, [{file, %{}, nil}, {file, global, {:excluded, "machine_global"}}])
    assert Store.failed?(store, file)

    lane(dir, store, [{file, global, nil}])
    refute Store.failed?(store, file)
  end

  @tag subject: "Gatehouse.Tests.Store/failure-record-in-tier-store"
  test "a tier store keeps its own failure record beside it", %{tmp_dir: dir} do
    tier = Path.join([dir, "lagrange-test-tiers", "integration_docker"])
    plain = Path.join(dir, "lagrange-test-passes")
    file = "packages/lagrange_host/test/scenario_test.exs"

    lane(dir, tier, [{file, %{}, {:failed, []}}])
    assert Store.failed?(tier, file)
    refute Store.failed?(plain, file)
  end
end
