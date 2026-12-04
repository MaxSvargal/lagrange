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

  @tag subject: "Lagrange.Engine.Test.stop_started_by/1/stops-the-stage-that-calls-it"
  test "a stage that stops its test's stages is stopped too" do
    test = self()

    {:ok, stage} =
      Task.Supervisor.start_child(Lagrange.Engine.RoleSupervisor, fn ->
        receive do
          :go -> Lagrange.Engine.Test.stop_started_by(test)
        end

        send(test, :survived)
      end)

    ref = Process.monitor(stage)
    send(stage, :go)

    assert_receive {:DOWN, ^ref, :process, ^stage, :killed}, 5_000
    refute_received :survived
  end
end
