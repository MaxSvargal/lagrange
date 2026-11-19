defmodule Lagrange.Integrations.SmsChannelTest do
  @moduledoc """
  `accounts/FR-093` over the kernel's SMS channel: a notification on `:sms`
  goes through the organization's active default SMS connection, and by
  email instead when the organization has none or it is paused.
  """
  # protects: an SMS notification reaches the person through the organization's connection or by email, never nowhere
  # Sync: node_global -- `Declaration.load!/0` writes a persistent term
  use Lagrange.Platform.DataCase, async: false

  import Lagrange.TestKit.Context, only: [scope_for: 2]
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.Notification
  alias Lagrange.Integrations
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Product.Declaration

  @phone "+15550100"

  defmodule Shift do
    @moduledoc false
    @behaviour Lagrange.Accounts.Notification.Sender

    @impl true
    def render(_user, facts), do: %{title: Map.get(facts, :title, "Shift due")}
  end

  defmodule SmsProduct do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Sms")
      currency(:usd)
    end

    notifications do
      subject(:shift_due, sender: Lagrange.Integrations.SmsChannelTest.Shift)
      channel(:sms, adapter: Lagrange.Integrations.Channels.Sms)
    end

    integrations do
      provider(:fake_sms,
        direction: :sms,
        adapter: Lagrange.Integrations.Providers.Stub,
        stub?: true
      )
    end
  end

  setup do
    on_exit(fn -> Declaration.load!() end)
    with_config(:lagrange_kernel, product: SmsProduct)
    Declaration.load!()

    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)

    Ash.Seed.seed!(Lagrange.Accounts.MessengerLink, %{
      user_id: owner.id,
      channel: :sms,
      address: @phone,
      linked_at: DateTime.utc_now()
    })

    for {channel, enabled} <- [sms: true, email: false] do
      Ash.Seed.seed!(Lagrange.Accounts.NotificationPreference, %{
        user_id: owner.id,
        tenant_id: tenant.id,
        subject: :shift_due,
        channel: channel,
        enabled: enabled
      })
    end

    test = self()

    Req.Test.stub(Integrations, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      if List.last(conn.path_info) == "deliver", do: send(test, {:texted, URI.decode_query(body)})
      Req.Test.json(conn, %{"id" => "m-1"})
    end)

    %{tenant: tenant, owner: owner, scope: scope_for(tenant, owner)}
  end

  defp connect(ctx) do
    %{
      provider: :fake_sms,
      name: "Texts",
      settings: %{login: "acme"},
      credentials: %{password: "pw"}
    }
    |> Integrations.create_connection!(scope: ctx.scope)
    |> Integrations.activate!(scope: ctx.scope)
    |> Integrations.make_default!(scope: ctx.scope)
  end

  defp mailed(user) do
    receive do
      {:email, mail} ->
        if mail.to == [{"", to_string(user.email)}], do: 1 + mailed(user), else: mailed(user)
    after
      0 -> 0
    end
  end

  @tag subject: "Lagrange.Integrations.Channels.Sms/active-default-texts-title"
  test "an organization with an active SMS connection texts the person the title", ctx do
    connect(ctx)

    :ok = Notification.notify(ctx.tenant.id, :shift_due, nil, %{})

    assert_received {:texted, %{"to" => @phone, "text" => "Shift due"}}
    assert mailed(ctx.owner) == 0
  end

  @tag subject: "Lagrange.Integrations.Channels.Sms/paused-connection-goes-by-email"
  test "a paused SMS connection sends the notification by email once, and texts nothing", ctx do
    ctx |> connect() |> Integrations.pause!("Maintenance", scope: ctx.scope)

    :ok = Notification.notify(ctx.tenant.id, :shift_due, nil, %{})

    refute_received {:texted, _form}
    assert mailed(ctx.owner) == 1
  end

  @tag subject: "Lagrange.Integrations.Channels.Sms/no-connection-goes-by-email"
  test "an organization without an SMS connection gets the notification by email once", ctx do
    :ok = Notification.notify(ctx.tenant.id, :shift_due, nil, %{})

    refute_received {:texted, _form}
    assert mailed(ctx.owner) == 1
  end

  @tag subject: "Lagrange.Integrations.Channels.Sms/title-cut-to-one-part"
  test "a long title is cut to one part", ctx do
    connect(ctx)

    :ok =
      Notification.notify(ctx.tenant.id, :shift_due, nil, %{title: String.duplicate("a", 200)})

    assert_received {:texted, %{"text" => text}}
    assert text == String.duplicate("a", 160)
  end
end
