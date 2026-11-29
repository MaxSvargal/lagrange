defmodule Lagrange.Engine.Test.FollowTest do
  @moduledoc "`engine/FR-612`: the kit follows a finished stage's verdicts as the pipeline routes them."
  use Lagrange.Engine.Test.DataCase, async: true

  import Ecto.Query, only: [from: 2]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, scope: :platform_admin]

  defp finished_coder(scope, output) do
    tenant_id = Lagrange.Scope.tenant_id(scope)
    project = Generators.project(owner_ref: tenant_id)
    thread = Engine.open_thread!(tenant_id, project.id, %{title: "proof"}, scope: scope)

    run =
      %{
        tenant_id: tenant_id,
        thread_id: thread.id,
        project_id: project.id,
        pipeline: :proof_probe,
        route: :proof_probe,
        instruction: "build it"
      }
      |> Engine.admit_run!(scope: scope)
      |> Engine.start_run!(%{current_stage: :coder}, scope: scope)

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :coder, attempt: 1, input: %{"objective" => "build it"}},
        scope: scope
      )

    {:ok, stage} = Engine.finish_stage(stage, :ok, %{output: output}, scope: scope)
    {run, stage}
  end

  defp queued(run) do
    run.id
    |> jobs()
    |> Enum.map(&{&1.args["role"], &1.args["attempt"]})
  end

  defp jobs(run_id) do
    Oban.Repo.all(
      Oban.config(),
      from(j in Oban.Job,
        where: fragment("?->>'run_id' = ?", j.args, ^run_id) and j.state == "available"
      )
    )
  end

  @tag scenario: "engine/FR-612/S1"
  @tag subject: "engine/FR-612/S1/failed-proof-sends-run-back"
  test "a failed proof sends the run back to the coder's next attempt", %{scope: scope} do
    {run, stage} = finished_coder(scope, %{"summary" => "build it", "built" => true})

    run = Lagrange.Engine.Test.follow(run, stage, [{:proof, :failed, %{"failures" => 1}}])

    assert run.current_stage == :coder
    assert queued(run) == [{"coder", 2}]
  end

  @tag scenario: "engine/FR-612/S2"
  @tag subject: "engine/FR-612/S2/judging-recorded-output"
  test "judging a recorded build its proof passes hands off to the verifier", %{scope: scope} do
    {run, stage} = finished_coder(scope, %{"summary" => "build it", "built" => true})

    run = Lagrange.Engine.Test.judge(run, stage)

    assert run.current_stage == :verifier
    assert queued(run) == [{"verifier", 1}]
  end
end
