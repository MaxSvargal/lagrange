defmodule Lagrange.Engine.RefusalReasonTest do
  @moduledoc """
  `engine/FR-574`: `Run.:request` and `Gate.:answer` refuse with the
  facade's `Lagrange.Engine.Port.AgentRuns.Refused`, the engine's reason in
  its `detail`.
  """
  # protects: engine/FR-574/S4 - a refused start and a refused answer carry the facade's
  # Refused with the engine's reason, and the refused start leaves no run row.
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Port.AgentRuns.Refused
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "refusal-reason")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "refusals"}, scope: scope)
    {:ok, project: project, thread: thread}
  end

  @tag subject: "Lagrange.Engine.Run.Request/refusal-keeps-its-reason"
  test "a start refused on a deleted thread keeps its reason and leaves no run row", ctx do
    thread = Engine.delete_thread!(ctx.thread, scope: ctx.scope)

    assert {:error, %{errors: errors}} =
             Engine.request_run(thread.id, "build it", nil, scope: ctx.scope)

    assert [%Refused{reason: :thread_not_open, detail: {:thread_not_open, id, state}}] = errors
    assert {id, state} == {thread.id, thread.state}

    assert Exception.message(hd(errors)) ==
             crumbs("Run.request") <>
               "the run could not start: #{inspect({:thread_not_open, id, state})}"

    assert Engine.list_runs_for_thread!(thread.id, scope: ctx.scope) == []
  end

  @tag subject: "Lagrange.Engine.Gate.Answering/refusal-keeps-its-reason"
  test "an answer to a decided gate keeps gate_not_open with the gate's state", ctx do
    gate = decided_gate(ctx)

    assert {:error, %{errors: errors}} =
             Engine.answer_gate(gate, %{"action" => "approve"}, scope: ctx.scope)

    assert [%Refused{reason: :gate_not_open, detail: {:gate_not_open, gate_id, :decided}}] =
             errors

    assert gate_id == gate.id

    assert Exception.message(hd(errors)) ==
             crumbs("Gate.answer") <>
               "the run could not start: #{inspect({:gate_not_open, gate.id, :decided})}"
  end

  defp crumbs(action),
    do: "Bread Crumbs:\n  > Error returned from: Lagrange.Engine.#{action}\n\n\n"

  defp decided_gate(%{scope: scope, tenant: tenant, project: project, thread: thread}) do
    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: "say the thing",
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    run = Engine.start_run!(run, %{current_stage: :shout}, scope: scope)

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :shout, attempt: 1, input: %{"objective" => "say"}},
        scope: scope
      )

    {:ok, gate} = Gates.open(stage, :echo_ack, scope: scope)
    {:ok, _run} = Engine.answer_gate(gate, %{"action" => "approve"}, scope: scope)
    gate
  end
end
