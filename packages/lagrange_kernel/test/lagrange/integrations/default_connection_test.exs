defmodule Lagrange.Integrations.DefaultConnectionTest do
  @moduledoc """
  `platform/FR-291/S1` and `S2`: an organization has at most one default
  active connection per direction, a new default replaces the old in one
  transaction, and a delivery naming no connection goes through the default
  or is refused when there is none.
  """
  # protects: one default connection per direction, and deliveries through it
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  require Ash.Query

  alias Lagrange.Integrations
  alias Lagrange.Integrations.Connection
  alias Lagrange.Platform.TestSupport.Generators

  @message %{to: "+15550100", text: "Your order is ready"}

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)
    test = self()

    # Every call passes; a delivery reports the login it was made with.
    Req.Test.stub(Integrations, fn conn ->
      conn = Plug.Conn.fetch_query_params(conn)
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      params = URI.decode_query(body)

      if List.last(conn.path_info) == "deliver",
        do: send(test, {:delivered, params["login"]})

      Req.Test.json(conn, %{"id" => "m-1"})
    end)

    %{tenant: tenant, scope: scope_for(tenant, owner)}
  end

  defp active(ctx, login) do
    connection =
      Integrations.create_connection!(
        %{
          provider: :fake_sms,
          name: login,
          settings: %{login: login},
          credentials: %{password: "pw"}
        },
        scope: ctx.scope
      )

    Integrations.activate!(connection, scope: ctx.scope)
  end

  defp defaults(tenant_id) do
    Connection
    |> Ash.Query.filter(direction == :sms and default? == true)
    |> Ash.read!(tenant: tenant_id, authorize?: false)
    |> Enum.map(& &1.id)
  end

  @tag scenario: "platform/FR-291/S1"
  test "a new default replaces the old, and the next delivery goes through it", ctx do
    a = ctx |> active("a") |> Integrations.make_default!(scope: ctx.scope)
    b = active(ctx, "b")
    assert defaults(ctx.tenant.id) == [a.id]

    assert {:ok, %{default?: true}} = Integrations.make_default(b, scope: ctx.scope)
    assert defaults(ctx.tenant.id) == [b.id]

    assert {:ok, _receipt} = Integrations.deliver(ctx.tenant.id, :sms, @message)
    assert_received {:delivered, "b"}
  end

  @tag scenario: "platform/FR-291/S2"
  test "with no active connection for the direction, a delivery is refused and nothing is sent",
       ctx do
    assert {:error, :no_connection} = Integrations.deliver(ctx.tenant.id, :sms, @message)

    ctx
    |> active("a")
    |> Integrations.make_default!(scope: ctx.scope)
    |> Integrations.pause!("down", scope: ctx.scope)

    assert {:error, :no_connection} = Integrations.deliver(ctx.tenant.id, :sms, @message)
    refute_received {:delivered, _login}
  end

  @tag subject: "platform/FR-291/S1/a-paused-default-replaced-while-paused"
  test "a paused default replaced while paused comes back as not the default", ctx do
    a = ctx |> active("a") |> Integrations.make_default!(scope: ctx.scope)
    a = Integrations.pause!(a, "down", scope: ctx.scope)
    b = ctx |> active("b") |> Integrations.make_default!(scope: ctx.scope)

    assert {:ok, %{state: :active}} = Integrations.resume(a, scope: ctx.scope)
    assert defaults(ctx.tenant.id) == [b.id]
    assert {:ok, _receipt} = Integrations.deliver(ctx.tenant.id, :sms, @message)
    assert_received {:delivered, "b"}
  end
end
