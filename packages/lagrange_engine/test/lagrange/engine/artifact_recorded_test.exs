defmodule Lagrange.Engine.ArtifactRecordedTest do
  @moduledoc "A recorded artifact is announced as `:artifact_recorded` after its commit (`agents/FR-460`)."
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, scope: :platform_admin]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "announced")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "a"}, scope: scope)

    run =
      %{
        tenant_id: tenant.id,
        thread_id: thread.id,
        project_id: project.id,
        pipeline: :artifact_probe,
        route: :artifact_probe,
        instruction: "announce it"
      }
      |> Engine.admit_run!(scope: scope)
      |> Engine.start_run!(%{current_stage: :maker}, scope: scope)

    stage =
      Engine.begin_stage!(%{run_id: run.id, role: :maker, attempt: 1, input: %{}}, scope: scope)

    %{run: run, stage: stage}
  end

  defp announced(ctx) do
    ctx.run.id
    |> Engine.list_events_for_run!(scope: ctx.scope)
    |> Enum.filter(&(&1.kind == :artifact_recorded))
  end

  @tag subject: "Lagrange.Engine/each-recorded-artifact-has-one"
  test "each recorded artifact has one :artifact_recorded event naming it and its type", ctx do
    {:ok, stage} =
      Engine.finish_stage(ctx.stage, :ok, %{output: %{"goal" => "g"}, plan: %{"steps" => []}},
        scope: ctx.scope
      )

    artifacts = Engine.list_stage_artifacts!(stage.id, scope: ctx.scope)
    events = announced(ctx)

    assert artifacts != []

    assert Enum.sort(Enum.map(events, & &1.payload["artifact_id"])) ==
             Enum.sort(Enum.map(artifacts, & &1.id))

    for event <- events do
      artifact = Enum.find(artifacts, &(&1.id == event.payload["artifact_id"]))
      assert event.payload["type"] == to_string(artifact.type)
      assert event.stage_id == stage.id
    end
  end

  @tag subject: "Lagrange.Engine/record-rolled-back-transaction-announces"
  test "a record rolled back with its transaction announces nothing", ctx do
    {:ok, _topic} = Events.subscribe(ctx.run)

    assert {:error, :rolled_back} =
             Events.transact([Engine.Stage], fn ->
               {:ok, _stage} =
                 Engine.finish_stage(ctx.stage, :ok, %{output: %{"goal" => "g"}},
                   scope: ctx.scope
                 )

               {:error, :rolled_back}
             end)

    refute_receive {:run_event, %{kind: :artifact_recorded}}, 100
    assert announced(ctx) == []
  end
end
