defmodule Lagrange.Engine.Tenants.RunContentTest do
  @moduledoc """
  A run's children carry its organization in their own column and leave with
  it (`tenancy/FR-016/S2`, `S4`).
  """
  # Sync: shared_sandbox -- the removal reads every tenant table through the system repo.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Tenancy.Purge

  @children ~w(engine_run_events engine_stages engine_run_walls)

  defp scope do
    {:ok, scope} =
      Lagrange.Scope.for_tenant(Generators.Tenancy.active_tenant(),
        actor: Generators.Accounts.normal_actor()
      )

    scope
  end

  defp run_with_children(scope) do
    run = Generators.run(scope: scope)
    Engine.emit_run_event!(%{run_id: run.id, kind: :plan}, scope: scope)
    stage = Generators.stage(run: run, scope: scope)
    :ok = Lagrange.Engine.Walls.record(%{run_id: run.id, stage_id: stage.id, code: :stalled})
    run
  end

  defp count(table, tenant_id) do
    %{rows: [[count]]} =
      Repo.query!(~s{SELECT count(*) FROM "#{table}" WHERE "tenant_id" = $1}, [
        Ecto.UUID.dump!(tenant_id)
      ])

    count
  end

  defp counts(tenant_id), do: Map.new(@children, &{&1, count(&1, tenant_id)})

  @tag scenario: "tenancy/FR-016/S2"
  test "a child row takes its organization from its parent" do
    scope_a = scope()
    run = Generators.run(scope: scope_a)

    event = Engine.emit_run_event!(%{run_id: run.id, kind: :plan}, authorize?: false)

    %{rows: [[tenant_id]]} =
      Repo.query!("SELECT tenant_id FROM engine_run_events WHERE id = $1", [
        Ecto.UUID.dump!(event.id)
      ])

    assert Ecto.UUID.cast!(tenant_id) == Lagrange.Scope.tenant_id(scope_a)
  end

  @tag scenario: "tenancy/FR-016/S4"
  test "removing one organization leaves another's run children" do
    Repo.query!("CREATE TABLE IF NOT EXISTS sandbox_availability_backfill (owner_ref text)")
    [scope_a, scope_b] = [scope(), scope()]
    [tenant_a, tenant_b] = Enum.map([scope_a, scope_b], &Lagrange.Scope.tenant_id/1)
    run_with_children(scope_a)
    run_with_children(scope_b)

    a_before = counts(tenant_a)
    b_before = counts(tenant_b)

    for table <- @children do
      assert a_before[table] > 0, "organization A has no #{table} row to remove"
      assert b_before[table] > 0, "organization B has no #{table} row to keep"
    end

    assert {:ok, _counts} = Purge.run(tenant_a)

    assert counts(tenant_a) == Map.new(@children, &{&1, 0})
    assert count("engine_runs", tenant_a) == 0
    assert counts(tenant_b) == b_before
  end
end
