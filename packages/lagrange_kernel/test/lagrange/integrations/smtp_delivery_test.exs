defmodule Lagrange.Integrations.SmtpDeliveryTest do
  @moduledoc """
  `platform/FR-307`: a mail through an organization's SMTP connection
  leaves over verified TLS from the connection's sender, with a message id
  built from its reference, and a certificate for another name sends
  nothing.
  """
  # protects: an organization's mail is sent only to its own verified server, from its own address
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.Integrations
  alias Lagrange.Integrations.{Context, Failure, Receipt}
  alias Lagrange.Integrations.Providers.Smtp
  alias Lagrange.Platform.TestSupport.{Generators, SmtpServer}

  @settings %{
    relay: "smtp.studio.test",
    port: 465,
    tls: :ssl,
    username: "office@studio.test",
    from_address: "office@studio.test",
    from_name: "Studio"
  }

  @message %{to: "client@example.test", subject: "Invoice 17", text: "Your invoice is attached."}

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)
    %{tenant: tenant, scope: scope_for(tenant, owner)}
  end

  @tag scenario: "platform/FR-307/S1"
  test "delivered over TLS from the organization's address, its id built from the reference",
       ctx do
    server = SmtpServer.start(tls: :ssl, name: "smtp.studio.test")
    SmtpServer.route(server)

    %{
      provider: :smtp,
      name: "Studio mail",
      settings: @settings,
      credentials: %{password: "Pa55-word!"}
    }
    |> Integrations.create_connection!(scope: ctx.scope)
    |> Integrations.activate!(scope: ctx.scope)
    |> Integrations.make_default!(scope: ctx.scope)

    assert {:ok, %Receipt{status: :accepted, external_id: external_id}} =
             Integrations.deliver(ctx.tenant.id, :mail, @message, reference: "invoice-17")

    assert external_id =~ "queued as 7F3"

    assert_receive {:smtp_data, "office@studio.test", ["client@example.test"], data}
    assert data =~ ~r/^From: "?Studio"? <office@studio\.test>/m
    assert data =~ ~r/^Message-ID: <invoice-17@studio\.test>/mi
    assert data =~ "Invoice 17"
  end

  @tag scenario: "platform/FR-307/S2"
  test "a certificate for another name sends nothing and fails as transient", ctx do
    server = SmtpServer.start(tls: :ssl, name: "other.test")
    SmtpServer.route(server)

    context = %Context{
      tenant_id: ctx.tenant.id,
      connection_id: Ash.UUIDv7.generate(),
      provider: :smtp,
      adapter: Smtp,
      reference: "invoice-17",
      settings: @settings,
      secrets: %{password: "Pa55-word!"}
    }

    assert {:error, %Failure{permanent?: false, needs_person?: false, reason: reason}} =
             Smtp.deliver(context, @message)

    assert reason =~ ~r/certificate|hostname|tls_alert|handshake/i
    refute reason =~ "Pa55-word!"
    refute_received {:smtp_auth, _username}
    refute_received {:smtp_data, _from, _to, _data}
  end

  @tag subject: "platform/FR-307/mail-carries-sender-recipients-and-reference"
  test "the mail carries the sender's name, every recipient and the reference" do
    context = %Context{
      tenant_id: Ash.UUIDv7.generate(),
      connection_id: Ash.UUIDv7.generate(),
      provider: :smtp,
      reference: "r-1",
      settings: @settings
    }

    email = Smtp.email(context, %{@message | to: ["a@example.test", {"B", "b@example.test"}]})

    assert email.from == {"Studio", "office@studio.test"}
    assert email.to == [{"", "a@example.test"}, {"B", "b@example.test"}]
    assert email.headers["Message-ID"] == "<r-1@studio.test>"
  end
end
