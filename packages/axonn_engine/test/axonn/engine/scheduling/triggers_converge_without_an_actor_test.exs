defmodule Axonn.Engine.Scheduling.TriggersConvergeWithoutAnActorTest do
  @moduledoc """
  S6 -- `agents/schedule-from-the-resource/S6`.

  Every trigger in this change is declared `actor_persister(:none)`: no
  actor, no `context(:tenant_id)`. `Run`'s own policies say why that
  cannot simply mean "authorized as nobody" --

  > "The `:abandoned` and `:stranded` triggers run with `actor_persister:
  > :none` -- no actor, no `context(:tenant_id)` -- so without this bypass
  > the policies below would silently filter every run to nothing, not
  > converge them."

  -- and `bypass AshOban.Checks.AshObanInteraction do authorize_if(always())
  > end` is what stands in the actor's place, matched on the interaction
  being an `AshOban` one rather than on who is acting. This test proves the
  bypass is load-bearing rather than vacuous, two ways: the trigger's own
  worker converges a record with no actor at all, and the *identical* update
  action, called the ordinary way with no actor and no tenant context, is
  refused by the very policy the bypass exists to get past.
  """
  use Axonn.Engine.Test.DataCase, async: true
  # guards: agents-runs requirement: convergence runs with no actor, never silently refused
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  alias Axonn.Engine
  alias Axonn.Engine.Test.Generators
  alias Axonn.Engine.Test.Triggers

  @tag subject:
         "agents-runs/scheduling-triggers-converge-without-an-actor/trigger-s-worker-converges-record"
  test "the trigger's worker converges a record with no actor at all" do
    run = abandoned_run("s6-trigger")

    Triggers.enqueue_trigger!(run, :abandoned)
    result = Triggers.drain!()

    assert result.success == 1
    assert result.failure == 0
    assert result.cancelled == 0

    reloaded = Engine.get_run!(run.id, authorize?: false)
    assert reloaded.state == :cancelled
    assert reloaded.terminal_cause == :cancelled_thread_deleted
  end

  @tag subject:
         "agents-runs/scheduling-triggers-converge-without-an-actor/same-cancel-action-called-ordinary"
  test "the same :cancel action, called the ordinary way with no actor, is refused" do
    run = abandoned_run("s6-ordinary")

    # No actor, no tenant context, `authorize?: true` (the default) -- the
    # exact shape the bypass exists to get past. Without it, this is what
    # every trigger job would look like.
    assert {:error, %Ash.Error.Forbidden{}} =
             Engine.cancel_run(run, :cancelled_thread_deleted, %{},
               actor: nil,
               authorize?: true
             )

    # Unconverged: the ordinary path was refused, not silently applied.
    assert Engine.get_run!(run.id, authorize?: false).state == :running
  end

  # --- helpers ----------------------------------------------------------------

  # A running run whose thread was deleted without the delete's own hook, as
  # a node lost between the commit and the hook leaves it: what `:abandoned`
  # exists to converge.
  defp abandoned_run(label) do
    tenant = Generators.Tenancy.active_tenant()
    {:ok, scope} = Axonn.Scope.for_tenant(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: label)
    thread = Engine.open_thread!(tenant.id, project.id, %{title: label}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: label,
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    run = Engine.start_run!(run, %{current_stage: :shout}, scope: scope)

    thread
    |> Ecto.Changeset.change(state: :deleted, deleted_at: DateTime.utc_now())
    |> Axonn.Platform.TestRepo.update!()

    run
  end
end
