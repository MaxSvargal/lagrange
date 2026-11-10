defmodule Lagrange.Engine.ForkTest do
  @moduledoc "`Lagrange.Engine.Fork.fork/2` when the product cannot carry the open question."
  use Lagrange.Engine.Test.DataCase, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Engine
  alias Lagrange.Engine.Fork
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Test.EchoLifecycle
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "fork-test")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "fork"}, scope: scope)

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

    {:ok, _gate} = Gates.open(stage, :echo_ack, scope: scope)
    {:ok, run: run, thread: thread}
  end

  @tag scenario: "agents/FR-547/S1"
  test "agents/FR-547/S1: a refused on_fork still forks the history, with the reason logged",
       ctx do
    Process.put({EchoLifecycle, :on_fork}, {:error, :no_rows_to_link})

    log =
      capture_log(fn ->
        assert {:ok, %{thread: thread, run: nil}} = Fork.fork(ctx.run.id, scope: ctx.scope)
        send(self(), {:forked, thread})
      end)

    assert_received {:forked, thread}
    assert thread.id != ctx.thread.id
    assert log =~ "fork of run #{ctx.run.id} carries no open question"
    assert log =~ "no_rows_to_link"
    assert Engine.list_runs_for_thread!(thread.id, scope: ctx.scope) == []
  end
end
