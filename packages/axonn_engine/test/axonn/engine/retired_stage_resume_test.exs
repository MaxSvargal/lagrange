defmodule Axonn.Engine.RetiredStageResumeTest do
  @moduledoc "`agents/FR-395/S1`: a run parked at a retired stage resumes at the stage it reads as."
  use Axonn.Engine.Test.Case, async: true

  alias Axonn.Engine
  alias Axonn.Engine.Gates
  alias Axonn.Engine.Pipeline.Info
  alias Axonn.Engine.Test.EchoPipeline
  alias Axonn.Engine.Test.Report
  alias Axonn.Engine.Workers.StageWorker

  @tag subject: "Axonn.Engine/run-parked-whisper-resumes-say"
  test "a run parked at whisper resumes at say, completes, and records :declaration_read_as",
       ctx do
    thread =
      Engine.open_thread!(ctx.tenant.id, ctx.project.id, %{title: "whisper"}, scope: ctx.scope)

    run =
      %{
        tenant_id: ctx.tenant.id,
        thread_id: thread.id,
        project_id: ctx.project.id,
        pipeline: Info.pipeline_name(EchoPipeline),
        route: :echo,
        instruction: "say it twice",
        scope_snapshot: %{"tenant_id" => ctx.tenant.id}
      }
      |> Engine.admit_run!(scope: ctx.scope)
      |> Engine.start_run!(%{current_stage: :whisper}, authorize?: false)

    {:ok, gate} = Gates.open_for_run(run, :whisper, :echo_ack)

    %Report{run: run} =
      answer(%{Report.read(run.id, ctx.scope) | gate: gate}, :approve, drive: false)

    {:ok, _job} = StageWorker.enqueue(run, run.current_stage, %{"objective" => run.instruction})
    report = resume(Report.read(run.id, ctx.scope))

    assert report.run.state == :completed

    assert [%{payload: %{"from" => "whisper", "to" => "say"}}] =
             Enum.filter(report.events, &(&1.kind == :declaration_read_as))
  end
end
