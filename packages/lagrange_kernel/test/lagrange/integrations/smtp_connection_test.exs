defmodule Lagrange.Integrations.SmtpConnectionTest do
  @moduledoc """
  `platform/FR-306`: activating an organization's SMTP connection logs in
  without sending, and a relay on a private address is refused before any
  socket opens.
  """
  # protects: an organization's mail server is checked before use and never reached on a private address
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.Integrations
  alias Lagrange.Platform.TestSupport.{Generators, SmtpServer}

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)
    %{tenant: tenant, scope: scope_for(tenant, owner)}
  end

  defp connect(ctx, password, settings \\ %{}) do
    %{
      provider: :smtp,
      name: "Studio mail",
      settings:
        Map.merge(
          %{
            relay: "smtp.studio.test",
            port: 465,
            tls: :ssl,
            username: "office@studio.test",
            from_address: "office@studio.test",
            from_name: "Studio"
          },
          settings
        ),
      credentials: %{password: password}
    }
    |> Integrations.create_connection!(scope: ctx.scope)
  end

  defp state(connection),
    do:
      Ash.get!(Integrations.Connection, connection.id,
        tenant: connection.tenant_id,
        authorize?: false
      ).state

  @tag scenario: "platform/FR-306/S1"
  test "a wrong password leaves the connection a draft with the server's answer", ctx do
    server = SmtpServer.start(tls: :ssl, password: "Pa55-word!")
    SmtpServer.route(server)
    connection = connect(ctx, "wrong-password")

    assert {:error, error} = Integrations.activate(connection, scope: ctx.scope)
    assert Exception.message(error) =~ "refused the login"
    refute Exception.message(error) =~ "wrong-password"
    assert state(connection) == :draft

    assert_received {:smtp_auth, "office@studio.test"}
    refute_received {:smtp_data, _from, _to, _data}
  end

  @tag scenario: "platform/FR-306/S1"
  @tag subject: "platform/FR-306/S1/right-password-activates-without-sending"
  test "the right password activates the connection without sending a message", ctx do
    server = SmtpServer.start(tls: :starttls)
    SmtpServer.route(server)

    connection = connect(ctx, "Pa55-word!", %{port: 587, tls: :starttls})

    assert {:ok, %{state: :active}} = Integrations.activate(connection, scope: ctx.scope)
    assert_received {:smtp_auth, "office@studio.test"}
    refute_received {:smtp_data, _from, _to, _data}
  end

  @tag scenario: "platform/FR-306/S2"
  test "a relay resolving to a private address is refused before any connection", ctx do
    server = SmtpServer.start(tls: :ssl)
    SmtpServer.route(server, resolves_to: {10, 0, 0, 5})
    connection = connect(ctx, "Pa55-word!")

    assert {:error, error} = Integrations.activate(connection, scope: ctx.scope)
    assert Exception.message(error) =~ "address not allowed"
    assert state(connection) == :draft

    refute_received {:smtp_dialled, _address, _port}
    refute_received {:smtp_connected, _port}
  end
end
