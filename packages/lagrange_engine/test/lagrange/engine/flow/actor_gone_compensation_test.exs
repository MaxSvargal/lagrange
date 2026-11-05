defmodule Lagrange.Engine.Flow.ActorGoneCompensationTest do
  @moduledoc """
  `engine/FR-571`: a run whose person left fails without undoing the steps it
  finished, lists them under `compensation_pending`, and a member the run's
  policies permit undoes them, once.
  """
  # Sync: node_global -- drains the shared stages queue and binds a global telemetry handler.
  use Lagrange.Engine.Test.DataCase, async: false

  # protects: engine/FR-571 -- the work a departed person's run left done is listed, and only a permitted member undoes it, once

  alias Lagrange.Engine
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.ActorFlows.Order
  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:tenant]
  setup %{tenant: tenant} do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      fn _event, _measure, meta, _ -> send(test, {:hit, meta.step, meta.data}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)

    {user, _password} = Generators.Accounts.user()
    membership = Generators.Accounts.membership(user, tenant)
    {:ok, person} = Lagrange.Scope.for_tenant(tenant, actor: user)

    started = Test.run(Order, %{}, scope: person, until: :charge)
    assert hits() == [{:reserve, {:run, user.id}}]

    :ok = Lagrange.Accounts.withdraw_membership!(membership, authorize?: false)
    %{failed: Test.resume(started)}
  end

  defp hits do
    receive do
      {:hit, step, data} -> [{step, data} | hits()]
    after
      0 -> []
    end
  end

  defp field(payload, key), do: Map.get(payload, key, Map.get(payload, String.to_atom(key)))

  defp member(tenant, context \\ %{}) do
    {user, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(user, tenant)
    {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: user, context: context)
    scope
  end

  defp compensated(run_id) do
    for %{kind: :step_compensated, payload: payload} <-
          Engine.list_events_for_run!(run_id, authorize?: false),
        do: field(payload, "step")
  end

  @tag scenario: "engine/FR-571/S1"
  test "the failure names the finished step it left done, and does not undo it", %{
    failed: failed
  } do
    assert failed.run.state == :failed
    assert [terminal] = for(%{kind: :terminal, payload: payload} <- failed.events, do: payload)
    detail = field(terminal, "detail")
    assert field(detail, "reason") == "actor_unavailable"
    assert field(detail, "compensation_pending") == ["reserve"]
    assert hits() == []
    assert compensated(failed.run.id) == []
  end

  @tag scenario: "engine/FR-571/S2"
  test "a member the policies permit undoes it once, as themselves; a refused member undoes nothing",
       %{failed: failed, tenant: tenant} do
    token = member(tenant, %{api_grants: ["runs:read"]})

    assert {:error, %Ash.Error.Forbidden{}} = Engine.compensate_run(failed.run.id, scope: token)
    assert hits() == []

    scope = member(tenant)
    assert {:ok, detail} = Engine.compensate_run(failed.run.id, scope: scope)
    assert detail["compensated"] == ["reserve"]
    assert detail["compensation_pending"] == []
    assert hits() == [{:reserve, {:compensate, scope.actor.id}}]

    assert {:ok, ^detail} = Engine.compensate_run(failed.run.id, scope: scope)
    assert hits() == []
    assert compensated(failed.run.id) == ["reserve"]
  end

  @tag scenario: "engine/FR-571/S3"
  test "a user outside the run's tenant is refused and nothing is undone", %{
    failed: failed,
    tenant: tenant
  } do
    {stranger, _password} = Generators.Accounts.user()
    {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: stranger)

    assert {:error, %Ash.Error.Forbidden{}} = Engine.compensate_run(failed.run.id, scope: scope)
    assert hits() == []
    assert compensated(failed.run.id) == []
  end
end
