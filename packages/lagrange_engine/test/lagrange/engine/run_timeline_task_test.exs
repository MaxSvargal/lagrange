defmodule Mix.Tasks.Lagrange.Engine.Run.TimelineTest.RenderSource do
  @moduledoc false
  @behaviour Lagrange.Engine.Timeline.Source

  @impl true
  def spans(run_id), do: Process.get({__MODULE__, run_id}, [])
end

defmodule Mix.Tasks.Lagrange.Engine.Run.TimelineTest do
  @moduledoc "`engine/FR-599`: a run's waterfall merges the configured sources' spans with the engine's rows."
  # protects: engine/FR-599
  use Lagrange.Engine.Test.DataCase, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators
  alias Mix.Tasks.Lagrange.Engine.Run.Timeline
  alias Mix.Tasks.Lagrange.Engine.Run.TimelineTest.RenderSource

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "run-timeline")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "timeline"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: "time me"
        },
        scope: scope
      )

    stages =
      for attempt <- 1..2,
          do:
            Engine.begin_stage!(
              %{run_id: run.id, role: :say, attempt: attempt, input: %{}},
              scope: scope
            )

    {:ok, run: run, stages: stages}
  end

  @tag scenario: "engine/FR-599/S1"
  @tag subject: "engine/FR-599/S1/a-product-s-span-joins-the-waterfall"
  test "a configured source's span inside the second attempt is a third row after its start",
       ctx do
    second = List.last(ctx.stages)
    started = second.started_at || second.inserted_at

    Process.put({RenderSource, ctx.run.id}, [
      %{
        lane: "design",
        name: "render",
        started_at: DateTime.add(started, 5, :millisecond),
        ended_at: nil
      }
    ])

    with_config(:lagrange_engine, [{Lagrange.Engine.Timeline, sources: [RenderSource]}])

    assert [first_row, second_row, render] = rows(ctx)
    assert first_row.name =~ "say attempt 1"
    assert second_row.name =~ "say attempt 2"
    assert render.name =~ "render"
    assert render.at > second_row.at
  end

  @tag scenario: "engine/FR-599/S2"
  @tag subject: "engine/FR-599/S2/no-sources"
  test "with no sources the engine's rows alone are printed", ctx do
    with_config(:lagrange_engine, [{Lagrange.Engine.Timeline, sources: []}])

    assert [first_row, second_row] = rows(ctx)
    assert first_row.name =~ "say attempt 1"
    assert second_row.name =~ "say attempt 2"
  end

  defp rows(ctx) do
    capture_io(fn -> Timeline.run([ctx.run.id]) end)
    |> String.split("\n")
    |> Enum.flat_map(fn line ->
      case Regex.run(~r/^\s*\+(-?\d+)ms\s+\S+\s+(.*)$/, line) do
        [_, at, name] -> [%{at: String.to_integer(at), name: name}]
        nil -> []
      end
    end)
  end
end
