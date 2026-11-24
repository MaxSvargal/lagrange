defmodule Lagrange.Engine.Test.StopStartedByTest do
  @moduledoc "A stage the test stops mid-query leaves the test its sandbox (`testing/FR-068`)."
  use Lagrange.Engine.Test.DataCase, async: true

  @tag subject: "Lagrange.Engine.Test.stop_started_by/1/stops-between-queries"
  test "a stage stopped inside a transaction leaves the test its connection" do
    test = self()

    {:ok, stage} =
      Task.Supervisor.start_child(Lagrange.Engine.RoleSupervisor, fn ->
        Repo.transaction(fn ->
          send(test, :inside)
          Repo.query!("select pg_sleep(0.3)")
        end)

        receive do
          :never -> :ok
        end
      end)

    assert_receive :inside, 5_000
    Lagrange.Engine.Test.stop_started_by(test)

    refute Process.alive?(stage)
    assert %{rows: [[1]]} = Repo.query!("select 1")
  end
end
