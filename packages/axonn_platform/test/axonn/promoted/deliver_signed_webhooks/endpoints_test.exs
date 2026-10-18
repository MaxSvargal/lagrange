defmodule Axonn.Promoted.DeliverSignedWebhooks.EndpointsTest do
  @moduledoc """
  `webhooks/FR-002/S1` -- an endpoint at a private address is refused.
  `webhooks/FR-002/S2` -- one tenant cannot see another's endpoints, chosen or not:
  the read policy keeps them apart, not the tenant filter alone.
  `webhooks/FR-002/S3` -- only declared event types can be subscribed.
  """
  # Sync: swaps the node-wide `Axonn.Http.Destination` resolver.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Platform.TestSupport.Generators

  setup do
    previous = Application.get_env(:axonn, Axonn.Http.Destination)

    Application.put_env(:axonn, Axonn.Http.Destination,
      resolver: fn
        "inside.example.test" -> {:ok, [{192, 168, 1, 20}]}
        "lan.example.test" -> {:ok, [{10, 0, 0, 8}]}
        _public -> {:ok, [{93, 184, 215, 14}]}
      end
    )

    on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, Axonn.Http.Destination, previous),
        else: Application.delete_env(:axonn, Axonn.Http.Destination)
    end)

    :ok
  end

  defp member_scope do
    tenant = Generators.Tenancy.active_tenant()
    {user, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(user, tenant)
    {:ok, scope} = Axonn.Scope.for_tenant(tenant, actor: user)
    scope
  end

  defp register(scope, url, types \\ ["run.completed"]) do
    Axonn.Webhooks.Endpoint
    |> Ash.Changeset.for_create(:register, %{url: url, event_types: types}, scope: scope)
    |> Ash.create()
  end

  @tag subject: "webhooks/FR-002/loopback-private-and-privately-resolving-hosts"
  test "loopback, private and privately resolving hosts are refused by class" do
    scope = member_scope()

    for url <- [
          "https://127.0.0.1/hook",
          "https://lan.example.test/hook",
          "https://inside.example.test/hook"
        ] do
      assert {:error, error} = register(scope, url)
      assert Exception.message(error) =~ ~r/loopback|private/
    end

    assert Ash.read!(Axonn.Webhooks.Endpoint, scope: scope) == []
  end

  @tag subject: "webhooks/FR-002/a-member-of-tenant-a-lists"
  test "a member of tenant A, with or without A chosen, lists only A's endpoints and cannot read B's" do
    scope_a = member_scope()
    scope_b = member_scope()

    assert {:ok, endpoint_a} = register(scope_a, "https://a.example.test/hook")
    assert {:ok, endpoint_b} = register(scope_b, "https://b.example.test/hook")
    assert endpoint_a.secret =~ ~r/^whsec_/

    assert [%{id: id}] = Ash.read!(Axonn.Webhooks.Endpoint, scope: scope_a)
    assert id == endpoint_a.id

    assert {:error, _not_found} = Ash.get(Axonn.Webhooks.Endpoint, endpoint_b.id, scope: scope_a)

    ids = Axonn.Webhooks.Endpoint |> Ash.read!(actor: scope_a.actor) |> Enum.map(& &1.id)
    refute endpoint_b.id in ids, "a read with no tenant chosen showed another tenant's endpoint"
    assert {:error, _} = Ash.get(Axonn.Webhooks.Endpoint, endpoint_b.id, actor: scope_a.actor)
  end

  @tag subject: "webhooks/FR-002/the-catalogues-events-are-declared"
  test "a configured catalogue's events are declared and an undeclared type is refused by name" do
    assert Axonn.Webhooks.event_types() == Axonn.Platform.TestSupport.EventCatalogue.event_types()

    assert {:error, error} =
             register(member_scope(), "https://c.example.test/hook", ["nope.happened"])

    assert Exception.message(error) =~ "nope.happened"
  end
end
