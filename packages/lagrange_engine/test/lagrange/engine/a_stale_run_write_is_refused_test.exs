defmodule Lagrange.Engine.AStaleRunWriteIsRefusedTest do
  @moduledoc """
  An `Run` lifecycle write carrying a struct read before a concurrent
  ending is refused by the row's current state, not settled by the struct in
  memory (agents-runs, "a transition is settled by the update's own filter").

  `transition_state` checks the struct it is handed, which still says
  `:running`; only `Lagrange.Resource.Changes.RequireState`'s `state = 'running'`
  in the `UPDATE` sees that the row was cancelled. With the guard filtering
  nothing, the stale `:complete` overwrites the cancellation.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: agents-runs requirement: a transition is settled by the update's own filter

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @tag subject: "Lagrange.Engine/completion-built-read-taken-before"
  test "a completion built from a read taken before a cancellation leaves the run cancelled" do
    {run, scope} = running_run()
    read_while_running = Engine.get_run!(run.id, authorize?: false)

    assert {:ok, _cancelled} = Engine.cancel_run(run, :cancelled_by_user, %{}, scope: scope)

    assert {:error, error} = Engine.complete_run(read_while_running, scope: scope),
           "a completion carrying a struct read while running overwrote a cancelled run"

    assert Engine.Transitions.refused?(error),
           "the late completion must be refused as a lost race, got: #{inspect(error)}"

    assert Engine.get_run!(run.id, authorize?: false).state == :cancelled
  end

  defp running_run do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "stale-run")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "stale-run"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: "stale-run",
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    {Engine.start_run!(run, %{current_stage: :shout}, scope: scope), scope}
  end
end
