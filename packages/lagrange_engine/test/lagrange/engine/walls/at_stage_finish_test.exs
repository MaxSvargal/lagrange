defmodule Lagrange.Engine.Walls.AtStageFinishTest do
  @moduledoc """
  The walls recognised at stage finish (`agents/FR-291`): the
  `edit_drought` threshold, read through the stage's paged `:tool_call`
  events.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Walls.AtStageFinish
  alias Lagrange.Engine.Walls.Detect
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "walls")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "walls"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :report,
          instruction: "build",
          environment_id: Ash.UUID.generate()
        },
        scope: scope
      )

    run = Engine.start_run!(run, %{}, scope: scope)
    {:ok, run: run, scope: scope, admin: Generators.Accounts.platform_admin()}
  end

  defp reads(n), do: for(i <- 1..n, do: {"Read", %{"file_path" => "lib/f#{i}.ex"}})

  defp walls_after(ctx, role, calls) do
    stage = Engine.begin_stage!(%{run_id: ctx.run.id, role: role, attempt: 1}, scope: ctx.scope)

    calls
    |> Enum.with_index()
    |> Enum.each(fn {{name, input}, i} ->
      for status <- ["invoked", "ok"] do
        payload = %{
          "tool_use_id" => "t#{i}",
          "name" => name,
          "input" => input,
          "status" => status
        }

        payload = if status == "ok", do: Map.put(payload, "result", ""), else: payload

        Engine.emit_run_event!(
          %{run_id: ctx.run.id, stage_id: stage.id, kind: :tool_call, payload: payload},
          scope: ctx.scope
        )
      end
    end)

    :ok = AtStageFinish.record(stage)
    Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
  end

  @tag subject: "Lagrange.Engine/24-calls-without-write-record"
  test "24 calls without a write record nothing (boundary)", ctx do
    assert walls_after(ctx, :report_writer, reads(24)) == []
  end

  @tag subject: "Lagrange.Engine/25-calls-without-write-record"
  test "25 calls without a write record one edit_drought", ctx do
    assert [wall] = walls_after(ctx, :report_writer, reads(25))
    assert wall.code == :edit_drought
    assert wall.detail["calls"] == 25
    assert wall.detail["tools"] == ["Read"]
  end

  @tag subject: "Lagrange.Engine/write-middle-restarts-count"
  test "a write in the middle restarts the count", ctx do
    calls = reads(20) ++ [{"Edit", %{"file_path" => "lib/a.ex"}}] ++ reads(20)
    assert walls_after(ctx, :report_writer, calls) == []
  end

  @tag subject: "Lagrange.Engine/drought-coder-s-wall-only"
  test "a drought is a coder's wall only", ctx do
    assert walls_after(ctx, :report_signer, reads(30)) == []
  end

  @tag subject: "Lagrange.Engine.Walls.Detect/fold-counts-run-repeats-once"
  test "the fold counts a run of repeats once however long it grows" do
    call = %{name: "Read", input: %{"a" => 1}}
    state = Enum.reduce(1..7, Detect.new(:say), fn _, s -> Detect.step(s, call) end)
    assert [{:repeated_tool_call, 1, %{"tool" => "Read", "longest" => 7}}] = Detect.walls(state)
  end
end
