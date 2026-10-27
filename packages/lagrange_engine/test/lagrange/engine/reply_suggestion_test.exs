defmodule Lagrange.Engine.ReplySuggestionTest do
  @moduledoc "A run's suggestions are its tenant's alone, and the newest set is its own (`agents/FR-293`)."
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  setup do
    scope = scope!()
    run = Generators.Engine.run(scope: scope)
    {:ok, scope: scope, run: run}
  end

  defp scope! do
    scope = scope_for(Generators.Tenancy.active_tenant().id)
    scope
  end

  defp offer!(run, scope, role, label) do
    Engine.offer_reply_suggestion!(
      %{
        run_id: run.id,
        tenant_id: run.tenant_id,
        role: role,
        items: [%{"label" => label, "message" => label}]
      },
      scope: scope
    )
  end

  @tag subject: "Lagrange.Engine/another-tenant-reads-none-run"
  test "another tenant reads none of a run's suggestions", ctx do
    offered = offer!(ctx.run, ctx.scope, :say, "Add a cart")
    other = scope!()

    assert {:ok, [%{id: id}]} =
             Engine.list_reply_suggestions_for_run(ctx.run.id, scope: ctx.scope)

    assert id == offered.id
    assert {:ok, []} = Engine.list_reply_suggestions_for_run(ctx.run.id, scope: other)
    assert {:ok, nil} = Engine.latest_reply_suggestion(ctx.run.id, scope: other)
  end

  @tag subject: "Lagrange.Engine/latest-newer-two-sets-run"
  test "latest is the newer of two sets in a run", ctx do
    offer!(ctx.run, ctx.scope, :say, "Add a cart")
    newer = offer!(ctx.run, ctx.scope, :shout, "Fix the empty cart")

    assert {:ok, %{id: id, role: :shout}} =
             Engine.latest_reply_suggestion(ctx.run.id, scope: ctx.scope)

    assert id == newer.id
  end

  @tag subject: "Lagrange.Engine/set-cannot-written-against-another"
  test "a set cannot be written against another tenant's run", ctx do
    other = scope!()

    assert_raise Ash.Error.Forbidden, fn ->
      offer!(ctx.run, other, :say, "Add a cart")
    end
  end
end
