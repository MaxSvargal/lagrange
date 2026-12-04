defmodule Lagrange.Integrations.SmtpExchangeLogTest do
  @moduledoc """
  `platform/FR-310`: a mail through an organization's SMTP connection is
  recorded in the exchange log with the server, port, TLS mode, sender,
  recipient count, size and reply, and without the password in any form
  the login used.
  """
  # protects: an organization's mail password never reaches the exchange log or the application log
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.Integrations
  alias Lagrange.Platform.TestSupport.{Generators, SmtpServer}

  @username "office@studio.test"
  @password "Pa55-word!"

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)
    %{tenant: tenant, scope: scope_for(tenant, owner)}
  end

  @tag scenario: "platform/FR-310/S1"
  test "a logged delivery names the exchange and carries no password", ctx do
    server = SmtpServer.start(tls: :ssl, username: @username, password: @password)
    SmtpServer.route(server)

    log =
      capture_log(fn ->
        %{
          provider: :smtp,
          name: "Studio mail",
          settings: %{
            relay: "smtp.studio.test",
            port: 465,
            tls: :ssl,
            username: @username,
            from_address: "office@studio.test",
            from_name: "Studio"
          },
          credentials: %{password: @password}
        }
        |> Integrations.create_connection!(scope: ctx.scope)
        |> Integrations.activate!(scope: ctx.scope)
        |> Integrations.make_default!(scope: ctx.scope)

        assert {:ok, _receipt} =
                 Integrations.deliver(
                   ctx.tenant.id,
                   :mail,
                   %{to: "client@example.test", subject: "Invoice 17", text: "Attached."},
                   reference: "invoice-17"
                 )
      end)

    assert {:ok, %{results: [entry]}} =
             Integrations.exchanges_for_message(ctx.tenant.id, "invoice-17", scope: ctx.scope)

    assert entry.operation == :deliver
    assert entry.outcome == :ok
    assert entry.request["server"] == "smtp.studio.test"
    assert entry.request["port"] == 465
    assert entry.request["tls"] == "ssl"
    assert entry.request["from"] == "office@studio.test"
    assert entry.request["recipients"] == 1
    assert is_integer(entry.request["size"]) and entry.request["size"] > 0
    assert entry.response["reply"] == "250 2.0.0 queued as 7F3"

    forms = [
      @password,
      Base.encode64(@password),
      Base.encode64(<<0, @username::binary, 0, @password::binary>>),
      Base.encode64("#{@username}:#{@password}")
    ]

    for form <- forms do
      refute inspect(entry) =~ form
      refute log =~ form
    end
  end
end
