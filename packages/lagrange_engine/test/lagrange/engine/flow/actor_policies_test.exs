defmodule Lagrange.Engine.Flow.ActorPoliciesTest do
  @moduledoc """
  `engine/FR-555`: the `{:action, resource, action}` executor runs under the
  run's person, so the product's policies decide with them, and each step
  records who acted and which action ran.
  """
  # Sync: node_global -- drains the shared stages queue and binds a global telemetry handler.
  use Lagrange.Engine.Test.DataCase, async: false

  # protects: engine/FR-555 -- a flow cannot do what its person cannot, and shows who acted

  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.ActorFlows.Approve
  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:tenant]
  setup do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      fn _event, _measure, meta, _ -> send(test, {:hit, meta.step, meta.data}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
    :ok
  end

  defp person(tenant, prefix) do
    {user, _password} =
      Generators.Accounts.user(
        email: "#{prefix}-#{System.unique_integer([:positive])}@example.test"
      )

    _membership = Generators.Accounts.membership(user, tenant)
    {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: user)
    {user, scope}
  end

  defp field(payload, key), do: Map.get(payload, key, Map.get(payload, String.to_atom(key)))

  @tag scenario: "engine/FR-555/S1"
  test "a flow cannot do what the person cannot", %{tenant: tenant} do
    {_cashier, scope} = person(tenant, "cashier")

    report = Test.run(Approve, %{"payment" => "p-1"}, scope: scope)

    assert report.run.state == :failed
    assert report.run.terminal_cause == :execution_failed
    assert [terminal] = for(%{kind: :terminal, payload: payload} <- report.events, do: payload)
    assert field(field(terminal, "detail"), "reason") =~ "Forbidden"
    refute_received {:hit, :approved, _payment}
  end
end
