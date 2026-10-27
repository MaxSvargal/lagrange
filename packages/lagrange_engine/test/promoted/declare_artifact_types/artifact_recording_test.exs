defmodule Lagrange.Promoted.DeclareArtifactTypes.ArtifactRecordingTest do
  @moduledoc """
  `engine/FR-401/S1` -- a completed stage records its produced types.
  `engine/FR-401/S2` -- a failing extract leaves the stage finished.
  `engine/FR-401/S3` -- a failed stage records nothing.
  `engine/FR-401/S4` -- the successor's input names what it consumed.

  Runs the test-support pipeline `Lagrange.Engine.Test.ArtifactPipeline`
  (declared name `:artifact_probe`): stage `:maker` produces `:plan` and
  `:steps`; stage `:taker` consumes `:plan` and produces `:broken`, whose
  extract hook raises.

  Promoted out of the archived change declare-artifact-types.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, scope: :platform_admin]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "artifacts")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "a"}, scope: scope)

    run =
      %{
        tenant_id: tenant.id,
        thread_id: thread.id,
        project_id: project.id,
        pipeline: :artifact_probe,
        route: :artifact_probe,
        instruction: "make a plan"
      }
      |> Engine.admit_run!(scope: scope)
      |> Engine.start_run!(%{current_stage: :maker}, scope: scope)

    %{run: run}
  end

  defp stage!(run, role, scope, input \\ %{}) do
    Engine.begin_stage!(%{run_id: run.id, role: role, attempt: 1, input: input}, scope: scope)
  end

  defp declared_artifacts(run, scope) do
    run.id
    |> Engine.list_run_artifacts!(scope: scope)
    |> Enum.reject(&(&1.type in Lagrange.Engine.Artifacts.engine_types()))
  end

  defp finish!(stage, outcome, output, scope) do
    {:ok, stage} = Engine.finish_stage(stage, outcome, %{output: output}, scope: scope)
    stage
  end

  @tag subject: "Lagrange.Engine.Artifacts/stage-finishing-ok-records-one"
  test "engine/FR-401/S1 -- a stage finishing :ok records one artifact per produced type", ctx do
    stage = ctx.run |> stage!(:maker, ctx.scope) |> finish!(:ok, %{"goal" => "g"}, ctx.scope)

    artifacts = declared_artifacts(ctx.run, ctx.scope)

    assert artifacts |> Enum.map(& &1.type) |> Enum.sort() == [:plan, :steps]
    assert Enum.all?(artifacts, &(&1.stage_id == stage.id))
    assert Enum.all?(artifacts, &(is_binary(&1.digest) and &1.digest != ""))

    # recording the same stage again leaves one artifact per type
    :ok = Lagrange.Engine.Artifacts.record_produced(ctx.run, stage, ctx.scope)
    assert length(declared_artifacts(ctx.run, ctx.scope)) == 2
  end

  @tag subject: "Lagrange.Engine.Artifacts/extract-hook-that-raises-leaves"
  test "engine/FR-401/S2 -- an extract hook that raises leaves the stage :ok and the run as it was",
       ctx do
    ctx.run |> stage!(:maker, ctx.scope) |> finish!(:ok, %{"goal" => "g"}, ctx.scope)
    before = Engine.get_run!(ctx.run.id, scope: ctx.scope)

    ref =
      :telemetry_test.attach_event_handlers(self(), [
        [:lagrange, :engine, :artifact, :record_failed]
      ])

    taker = ctx.run |> stage!(:taker, ctx.scope) |> finish!(:ok, %{}, ctx.scope)

    assert taker.outcome == :ok
    assert Engine.get_run!(ctx.run.id, scope: ctx.scope).state == before.state

    refute Enum.any?(
             Engine.list_run_artifacts!(ctx.run.id, scope: ctx.scope),
             &(&1.type == :broken)
           )

    stage_id = taker.id

    assert_received {[:lagrange, :engine, :artifact, :record_failed], ^ref, _,
                     %{stage_id: ^stage_id, type: :broken}}
  end

  @tag subject: "Lagrange.Engine.Artifacts/stage-finishing-with-failure-outcome"
  test "engine/FR-401/S3 -- a stage finishing with a failure outcome records nothing", ctx do
    ctx.run
    |> stage!(:maker, ctx.scope)
    |> finish!(:unexpected_fault, %{"goal" => "g"}, ctx.scope)

    assert declared_artifacts(ctx.run, ctx.scope) == []
  end

  @tag subject: "Lagrange.Engine.Pipeline/successor-input-names-artifact-it"
  test "engine/FR-401/S4 -- the successor's input names the artifact it consumes", ctx do
    maker = ctx.run |> stage!(:maker, ctx.scope) |> finish!(:ok, %{"goal" => "g"}, ctx.scope)
    plan = Engine.latest_artifact!(ctx.run.id, :plan, scope: ctx.scope)

    run = Engine.get_run!(ctx.run.id, scope: ctx.scope)
    input = Lagrange.Engine.Pipeline.handoff_input(run, maker)

    assert input["artifacts"] == %{"plan" => plan.id}
  end
end
