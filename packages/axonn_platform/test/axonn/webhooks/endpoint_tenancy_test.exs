defmodule Axonn.Webhooks.EndpointTenancyTest do
  @moduledoc """
  `webhooks/FR-002` -- the read policy, not the tenant filter alone, keeps a
  tenant's endpoints from a member of another tenant.
  """
  # Sync: sets the destination resolver, which is node-global.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Webhooks.Endpoint

  setup do
    previous = Application.get_env(:axonn, Axonn.Http.Destination)

    Application.put_env(:axonn, Axonn.Http.Destination,
      resolver: fn _host -> {:ok, [{93, 184, 215, 14}]} end
    )

    on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, Axonn.Http.Destination, previous),
        else: Application.delete_env(:axonn, Axonn.Http.Destination)
    end)
  end

  defp member do
    tenant = Generators.Tenancy.active_tenant()
    {user, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(user, tenant)
    {:ok, scope} = Axonn.Scope.for_tenant(tenant, actor: user)
    {user, scope}
  end

  defp register!(scope, url) do
    Endpoint
    |> Ash.Changeset.for_create(:register, %{url: url, event_types: ["run.completed"]},
      scope: scope
    )
    |> Ash.create!()
  end

  test "a read with no tenant chosen shows a member no other tenant's endpoint" do
    {user_a, scope_a} = member()
    {_user_b, scope_b} = member()
    register!(scope_a, "https://a.example.test/hook")
    endpoint_b = register!(scope_b, "https://b.example.test/hook")

    ids = Endpoint |> Ash.read!(actor: user_a) |> Enum.map(& &1.id)
    refute endpoint_b.id in ids
    assert {:error, _} = Ash.get(Endpoint, endpoint_b.id, actor: user_a)
  end
end
