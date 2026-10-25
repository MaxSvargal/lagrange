defmodule Axonn.Engine.StageExecutionTest do
  @moduledoc """
  A tool stage on the one stage path (`agents/FR-416`): its clock, its retry,
  and one run through `StageWorker`, on `Axonn.Engine.Test.ReusePipeline`.
  """
  # Sync: node_global -- drains the node's :stages queue, which other tests enqueue into.
  use Axonn.Engine.Test.DataCase, async: false

  require Ash.Query

  alias Axonn.Engine
  alias Axonn.Engine.Executor
  alias Axonn.Engine.Pipelines
  alias Axonn.Engine.Roles.Context
  alias Axonn.Engine.Stage
  alias Axonn.Engine.StageClock
  alias Axonn.Engine.StageExecution
  alias Axonn.Engine.Test.StageHarness
  alias Axonn.Engine.Workers.StageWorker

  @moduletag given: [:tenant, scope: :platform_admin]

  defp calls do
    receive do
      {:executed, :counting, _role} -> 1 + calls()
    after
      0 -> 0
    end
  end

  @tag subject: "Axonn.Engine.StageClock/tool-stage-runs-ceiling-without"
  test "a tool stage runs to its ceiling without a silence stop" do
    clock = StageClock.start(:none, 60_000, 0)

    assert StageClock.slice_ms(clock, 59_000) <= 1_000
    assert {:run, _} = StageClock.judge(clock, 59_999, :none)
    assert {:stop, :ceiling, 60_000} = StageClock.judge(clock, 60_000, :none)
  end

  @tag subject: "Axonn.Engine.StageExecution/retried-job-does-not-rerun"
  test "a retried job does not rerun a finished tool stage", %{scope: scope} do
    run = StageHarness.run!(scope, instruction: "render once")
    {:ok, stage} = StageHarness.run_stage(run, :render, scope)
    assert stage.outcome == :ok
    assert calls() == 1

    run = Engine.get_run!(run.id, scope: scope)
    {:ok, module} = Executor.implementation(Pipelines.for_run(run), {:render, nil})
    {:ok, context} = Context.new(run, stage, module)
    _ = StageExecution.execute(%{context | resumed?: true}, :existing)

    assert calls() == 0
    assert {:ok, %{outcome: :ok}} = Engine.get_stage(stage.id, scope: scope)
  end

  @tag subject: "Axonn.Engine.Workers.StageWorker/tool-stage-run-through-stageworker"
  test "a tool stage run through StageWorker leaves one accounted stage row",
       %{scope: scope} do
    run = StageHarness.run!(scope, instruction: "render through the worker")
    {:ok, _job} = StageWorker.enqueue(run, :render, %{"instruction" => run.instruction})

    Oban.drain_queue(queue: :stages)
    assert calls() == 1

    assert [stage] =
             Stage
             |> Ash.Query.filter(run_id == ^run.id)
             |> Ash.read!(authorize?: false)

    assert stage.role == :render
    assert stage.outcome == :ok
    account = Map.fetch!(Engine.Invocations.account([stage.id], authorize?: false), stage.id)
    assert is_integer(account.duration_ms)
    assert account.tool_calls == 1
    assert %{"executor" => "tool", "tool" => "counting"} = stage.manifest["tool"]
  end
end
