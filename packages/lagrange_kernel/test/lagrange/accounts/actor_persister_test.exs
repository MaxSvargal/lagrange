defmodule Lagrange.Accounts.ActorPersisterTest do
  @moduledoc "The kernel's actor persister stores a user and reloads them only while a member (engine/FR-554)."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts.ActorPersister
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    {user, _password} = Generators.Accounts.user()
    tenant = Generators.Tenancy.active_tenant()
    membership = Generators.Accounts.membership(user, tenant)
    %{user: user, tenant: tenant, membership: membership}
  end

  defp stored(user, tenant_id), do: Map.put(ActorPersister.store(user), "tenant_id", tenant_id)

  @tag subject: "Lagrange.Accounts.ActorPersister/reloads-a-member"
  test "a member's stored reference reloads the user", %{user: user, tenant: tenant} do
    assert ActorPersister.store(user) == %{
             "resource" => "Lagrange.Accounts.User",
             "id" => user.id
           }

    assert {:ok, %Lagrange.Accounts.User{id: id}} = ActorPersister.lookup(stored(user, tenant.id))
    assert id == user.id
  end

  @tag subject: "Lagrange.Accounts.ActorPersister/removed-member-does-not-load"
  test "a user removed from the company no longer loads", %{
    user: user,
    tenant: tenant,
    membership: membership
  } do
    reference = stored(user, tenant.id)
    :ok = Lagrange.Accounts.withdraw_membership!(membership, authorize?: false)

    assert {:error, _forbidden} = ActorPersister.lookup(reference)
  end

  @tag subject: "Lagrange.Accounts.ActorPersister/other-tenant-does-not-load"
  test "a reference does not load in a company the user is not in", %{user: user} do
    assert {:error, _forbidden} =
             ActorPersister.lookup(stored(user, Generators.Tenancy.active_tenant().id))
  end

  @tag subject: "Lagrange.Accounts.ActorPersister/stores-only-users"
  test "an actor that is not a user stores and loads as nil" do
    assert ActorPersister.store(%{id: Ash.UUID.generate()}) == nil
    assert ActorPersister.lookup(nil) == {:ok, nil}
  end
end
