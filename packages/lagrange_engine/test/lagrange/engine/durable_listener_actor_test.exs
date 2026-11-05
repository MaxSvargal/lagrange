defmodule Lagrange.Engine.DurableListenerActorTest do
  @moduledoc """
  `engine/FR-570`: a durable listener's job runs its action as its stored
  person only while that person is a member of the job's tenant. An order
  placed in a tenant stands in for any emitter, and the stock's `:reserve`
  for any durable listener.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo
  use ExUnitProperties

  # protects: engine/FR-570 -- a durable listener never acts for a person outside its tenant

  import ExUnit.CaptureLog

  require Ash.Query

  alias Lagrange.Engine.Test.ListenerFlows.Order
  alias Lagrange.Outbox.SignalReceipt
  alias Lagrange.Platform.TestSupport.Generators

  @worker AshOban.Signals.Worker

  defp place(tenant, user) do
    order_id = Ash.UUID.generate()

    :ok =
      Order
      |> Ash.ActionInput.for_action(:place, %{order_id: order_id},
        tenant: tenant.id,
        actor: user,
        authorize?: false
      )
      |> Ash.run_action()

    [job] =
      for job <- all_enqueued(worker: @worker),
          job.args["payload"]["order_id"] == order_id,
          do: job

    {order_id, job}
  end

  defp receipts(tenant) do
    SignalReceipt
    |> Ash.Query.filter(tenant_id == ^tenant.id)
    |> Ash.read!(authorize?: false)
  end

  defp member(tenant) do
    {user, _password} = Generators.Accounts.user()
    {user, Generators.Accounts.membership(user, tenant)}
  end

  setup do
    %{tenant: Generators.Tenancy.active_tenant()}
  end

  @tag scenario: "engine/FR-570/S1"
  test "a member who left before the job ran is not acted for", %{tenant: tenant} do
    {user, membership} = member(tenant)
    {order_id, job} = place(tenant, user)
    :ok = Lagrange.Accounts.withdraw_membership!(membership, authorize?: false)

    log =
      capture_log(fn ->
        assert {:cancel, :actor_unavailable} = perform_job(@worker, job.args)
      end)

    refute_received {:reserved, ^order_id, _tenant, _actor}
    assert receipts(tenant) == []
    assert log =~ "actor_unavailable"
    assert log =~ tenant.id
    assert log =~ ~r/job \d+ in tenant/
    refute log =~ to_string(user.email)
    refute log =~ user.id
  end

  @tag scenario: "engine/FR-570/S2"
  test "a member still in the tenant is acted for", %{tenant: tenant} do
    {user, _membership} = member(tenant)
    {order_id, job} = place(tenant, user)

    assert :ok = perform_job(@worker, job.args)
    assert_received {:reserved, ^order_id, tenant_id, user_id}
    assert {tenant_id, user_id} == {tenant.id, user.id}
    assert [_receipt] = receipts(tenant)
  end

  @tag scenario: "engine/FR-570/S3"
  test "a stored actor naming no tenant is checked against the job's tenant", %{tenant: tenant} do
    {user, _password} = Generators.Accounts.user()
    {order_id, job} = place(tenant, user)
    assert job.args["actor"] == %{"resource" => "Lagrange.Accounts.User", "id" => user.id}

    capture_log(fn ->
      assert {:cancel, :actor_unavailable} = perform_job(@worker, job.args)
    end)

    refute_received {:reserved, ^order_id, _tenant, _actor}
    assert receipts(tenant) == []
  end

  @tag subject: "Lagrange.Outbox.Listener/no-job-acts-outside-its-tenant"
  property "no listener job acts for a person outside its tenant", %{tenant: tenant} do
    check all(
            joined? <- boolean(),
            left? <- boolean(),
            elsewhere? <- boolean(),
            max_runs: 8
          ) do
      {user, _password} = Generators.Accounts.user()
      membership = if joined?, do: Generators.Accounts.membership(user, tenant)
      if elsewhere?, do: Generators.Accounts.membership(user, Generators.Tenancy.active_tenant())
      {order_id, job} = place(tenant, user)

      if joined? and left?,
        do: Lagrange.Accounts.withdraw_membership!(membership, authorize?: false)

      answer = with_log(fn -> perform_job(@worker, job.args) end) |> elem(0)

      if joined? and not left? do
        assert answer == :ok
        assert_received {:reserved, ^order_id, _tenant, _actor}
      else
        assert answer == {:cancel, :actor_unavailable}
        refute_received {:reserved, ^order_id, _tenant, _actor}
      end
    end
  end
end
