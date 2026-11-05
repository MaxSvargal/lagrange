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
  alias Lagrange.Engine.Test.ActorFlows.Notes
  alias Lagrange.Engine.Test.ActorFlows.Payment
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

  @tag scenario: "engine/FR-555/S2"
  test "the step shows who acted", %{tenant: tenant} do
    {manager, scope} = person(tenant, "manager")

    report = Test.run(Approve, %{"payment" => "p-2"}, scope: scope)
    assert report.run.state == :completed
    assert_received {:hit, :approved, "p-2"}

    {:ok, status} = Lagrange.Engine.Flow.status(report.run.id, scope: scope)

    assert [step] = status.steps
    assert step.name == :approve_payment
    assert step.actor_ref["id"] == manager.id
    assert step.action_ref == %{"resource" => inspect(Payment), "action" => "approve"}
  end

  @tag scenario: "engine/FR-555/S2"
  @tag subject: "engine/FR-555/S2/each-step-its-own-actor"
  test "each step names the person it ran as, not the run's current one", %{tenant: tenant} do
    {manager, scope} = person(tenant, "manager")
    {deputy, _deputy_scope} = person(tenant, "deputy")

    started = Test.run(Notes, %{}, scope: scope, until: :note_later)
    reassign!(started.run, deputy, tenant)
    report = Test.resume(started)
    assert report.run.state == :completed

    {:ok, status} = Lagrange.Engine.Flow.status(report.run.id, scope: scope)

    assert [manager.id, deputy.id] == Enum.map(status.steps, & &1.actor_ref["id"])
  end

  # A later step that runs as someone else: the run's reference rewritten
  # between steps, as a reassignment would.
  defp reassign!(run, user, tenant) do
    ref = %{"resource" => "Lagrange.Accounts.User", "id" => user.id, "tenant_id" => tenant.id}
    snapshot = Map.put(run.scope_snapshot, "actor", ref)

    Repo.query!("UPDATE engine_runs SET scope_snapshot = $1 WHERE id = $2", [
      snapshot,
      Ecto.UUID.dump!(run.id)
    ])
  end
end
