defmodule Lagrange.Engine.RunDirectiveRowTest do
  @moduledoc """
  The row a person's sentence becomes, and what *pending* means on it
  (`agents/FR-092`).

  ## What this file is pinning

  Not that four actions exist. The requirement is that a sentence survives the
  connection that sent it and is delivered **exactly once**, and the part of
  that this resource owns is the definition of the pending set: a directive is
  pending while neither stamp is set, and leaves the set for good the moment
  one is. The composition that reads the set under a lock and hands it to a
  role is `Lagrange.Engine.Directives`; the loop that folds it into a dispatch is
  graded by `contract/run_directive_test.exs`.

  ⚠️ Two absences, not one. A run that ended with a sentence still pending
  stamps `undelivered_at` rather than deleting the row, so a `:pending` filter
  reading only `delivered_at` would hand an ended run's abandoned sentences
  back to the next boundary that asked -- which is the same sentence arriving
  twice, once as a delivery and once as a ghost.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "directives")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "directives"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          starting_stage: :say,
          instruction: "build a thing",
          environment_id: Ash.UUID.generate()
        },
        scope: scope
      )

    {:ok, scope: scope, run: run, tenant: tenant}
  end

  describe "a sentence addressed to a role" do
    @tag subject: "Lagrange.Engine/row-moment-accepted-waits-next"
    test "🔒 is a row the moment it is accepted, and it waits at the next boundary", ctx do
      directive = address(ctx, "keep going, do not start over")

      assert directive.role == :say
      assert directive.body == "keep going, do not start over"

      assert is_nil(directive.delivered_at)
      assert is_nil(directive.undelivered_at)

      assert [pending] = Engine.list_pending_directives!(ctx.run.id, scope: ctx.scope)
      assert pending.id == directive.id
    end

    @tag subject: "Lagrange.Engine/pending-set-person-s-order"
    test "🔒 the pending set is the person's order, oldest first", ctx do
      first = address(ctx, "first")
      second = address(ctx, "second")
      third = address(ctx, "third")

      assert ctx.run.id
             |> Engine.list_pending_directives!(scope: ctx.scope)
             |> Enum.map(& &1.id) == [first.id, second.id, third.id]
    end
  end

  describe "a stamped directive is out of the pending set" do
    @tag subject: "Lagrange.Engine/delivered-once-means-never-offered"
    test "🔒 delivered once means never offered again", ctx do
      directive = address(ctx, "use the gateway module")

      delivered = Engine.mark_directive_delivered!(directive, scope: ctx.scope)

      refute is_nil(delivered.delivered_at)
      assert is_nil(delivered.undelivered_at)

      # ⚠️ The exactly-once claim as this resource can state it: a second
      # boundary asking the same question is handed nothing.
      assert Engine.list_pending_directives!(ctx.run.id, scope: ctx.scope) == []
    end

    @tag subject: "Lagrange.Engine/abandoned-accounted-not-deleted"
    test "🔒 abandoned is accounted for, not deleted", ctx do
      directive = address(ctx, "add the health endpoint too")

      abandoned = Engine.mark_directive_undelivered!(directive, scope: ctx.scope)

      refute is_nil(abandoned.undelivered_at)
      assert is_nil(abandoned.delivered_at)

      # The row is still readable -- a person asked for this and is owed the
      # answer that nobody ever received it -- and it is not pending.
      assert Engine.list_pending_directives!(ctx.run.id, scope: ctx.scope) == []
      assert %{id: id} = Engine.get_run_directive!(directive.id, scope: ctx.scope)
      assert id == directive.id
    end
  end

  describe "a directive belongs to one tenant's run" do
    @tag subject: "Lagrange.Engine/another-tenant-s-scope-cannot"
    test "🔒 another tenant's scope cannot read it", ctx do
      directive = address(ctx, "only ours")

      other = Generators.Tenancy.active_tenant()
      other_scope = scope_for(other.id)

      assert Engine.list_pending_directives!(ctx.run.id, scope: other_scope) == []
      assert Engine.list_run_directives!(scope: other_scope) == []

      # The row is there, and our own scope sees it.
      assert [ours] = Engine.list_run_directives!(scope: ctx.scope)
      assert ours.id == directive.id
    end
  end

  defp address(ctx, body) do
    Engine.address_run_directive!(
      %{run_id: ctx.run.id, role: :say, body: body},
      scope: ctx.scope
    )
  end
end
