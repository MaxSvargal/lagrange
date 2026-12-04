defmodule Lagrange.Integrations.MailChannelTest do
  @moduledoc """
  `platform/FR-309`: a notification by email goes through the organization's
  default active mail connection, through the platform's mailer once when it
  has none or it is paused, and sign-in mail always through the platform's
  mailer.
  """
  # protects: an organization's notification mail is sent once, and sign-in mail never leaves through its server
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import Lagrange.TestKit.Context, only: [scope_for: 2]
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.{IdentityMail, Notification, PasswordReset}
  alias Lagrange.Integrations
  alias Lagrange.Platform.TestSupport.{Generators, SmtpServer}

  @username "office@studio.test"
  @password "Pa55-word!"

  defmodule Invoice do
    @moduledoc false
    @behaviour Lagrange.Accounts.Notification.Sender

    @impl true
    def render(_user, _facts), do: %{title: "Invoice 17 is due"}
  end

  defmodule MailProduct do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Mail")
      currency(:usd)
    end

    notifications do
      subject(:invoice_due, sender: Lagrange.Integrations.MailChannelTest.Invoice, default: true)
      channel(:email, adapter: Lagrange.Integrations.Channels.Mail)
    end

    integrations do
      provider(:smtp, direction: :mail, adapter: Lagrange.Integrations.Providers.Smtp)
    end
  end

  setup do
    with_config(:lagrange_kernel, product: MailProduct)

    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)
    %{tenant: tenant, owner: owner, scope: scope_for(tenant, owner)}
  end

  defp connect(ctx) do
    server = SmtpServer.start(tls: :ssl, username: @username, password: @password)
    SmtpServer.route(server)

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
    |> tap(fn _connection -> forget_check() end)
  end

  defp forget_check do
    receive do
      {:smtp_dialled, _address, _port} -> forget_check()
      {:smtp_connected, _port} -> forget_check()
      {:smtp_auth, _username} -> forget_check()
    after
      0 -> :ok
    end
  end

  defp mailed(user) do
    receive do
      {:email, mail} ->
        if mail.to == [{"", to_string(user.email)}],
          do: [mail | mailed(user)],
          else: mailed(user)
    after
      0 -> []
    end
  end

  @tag scenario: "platform/FR-309/S1"
  test "an organization without a mail connection is told through the platform mailer", ctx do
    :ok = Notification.notify(ctx.tenant.id, :invoice_due, nil, %{})

    assert [mail] = mailed(ctx.owner)
    assert mail.from == Lagrange.Accounts.Notification.Mail.from_address()
  end

  @tag scenario: "platform/FR-309/S2"
  test "a paused connection sends the notification once through the platform mailer", ctx do
    ctx |> connect() |> Integrations.pause!("Maintenance", scope: ctx.scope)

    :ok = Notification.notify(ctx.tenant.id, :invoice_due, nil, %{})

    assert [_mail] = mailed(ctx.owner)
    refute_received {:smtp_connected, _port}
    refute_received {:smtp_data, _from, _to, _data}
  end

  @tag subject: "Lagrange.Integrations.Channels.Mail/active-connection-sends-it"
  test "an active connection sends the notification through the organization's server", ctx do
    connect(ctx)

    :ok = Notification.notify(ctx.tenant.id, :invoice_due, nil, %{})

    owner_address = to_string(ctx.owner.email)
    assert_receive {:smtp_data, _from, [^owner_address], data}
    assert data =~ "Invoice 17 is due"
    assert mailed(ctx.owner) == []
  end

  @tag scenario: "platform/FR-309/S3"
  test "a sign-in link is sent by the platform mailer, never the organization's", ctx do
    connect(ctx)

    signed_up = MapSet.new(all_enqueued(worker: IdentityMail), & &1.id)

    assert :ok = PasswordReset.request(to_string(ctx.owner.email), :en)

    for job <- all_enqueued(worker: PasswordReset), do: perform_job(PasswordReset, job.args)

    for job <- all_enqueued(worker: IdentityMail),
        not MapSet.member?(signed_up, job.id),
        do: perform_job(IdentityMail, job.args)

    assert [mail] = mailed(ctx.owner)
    assert mail.html_body =~ "/password-reset/"
    refute_received {:smtp_connected, _port}
    refute_received {:smtp_data, _from, _to, _data}
  end
end
