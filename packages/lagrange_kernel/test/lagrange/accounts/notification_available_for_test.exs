defmodule Lagrange.Accounts.NotificationAvailableForTest do
  @moduledoc """
  `accounts/FR-093/S1` and `S2`: a channel whose adapter answers that it
  cannot deliver for one organization goes by email there, once, and stays
  on in an organization where it can.
  """
  # protects: a notification on a channel the organization cannot use goes by email instead of nowhere
  # Sync: node_global -- `Declaration.load!/0` writes a persistent term
  use Lagrange.Platform.DataCase, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.Notification
  alias Lagrange.Accounts.NotificationPreference
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Product.Declaration

  defmodule Sms do
    @moduledoc false
    @behaviour Lagrange.Accounts.Notification.Channel

    # Delivery runs in the process that notifies, so the test names the
    # organizations without a provider in its own process.
    @impl true
    def available_for?(tenant_id), do: tenant_id not in Process.get(:sms_off, [])

    @impl true
    def deliver(%{address: user_id}, _description, _opts) do
      send(self(), {:texted, user_id})
      :ok
    end

    @impl true
    def address(user_id), do: {:ok, user_id}
  end

  defmodule Shift do
    @moduledoc false
    @behaviour Lagrange.Accounts.Notification.Sender

    @impl true
    def render(_user, _facts), do: %{title: "Shift due"}
  end

  defmodule SmsProduct do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Sms")
      currency(:usd)
    end

    notifications do
      subject(:shift_due, sender: Lagrange.Accounts.NotificationAvailableForTest.Shift)
      channel(:sms, adapter: Lagrange.Accounts.NotificationAvailableForTest.Sms)
    end
  end

  setup do
    on_exit(fn -> Declaration.load!() end)
    with_config(:lagrange_kernel, product: SmsProduct)
    Declaration.load!()

    without = Generators.Tenancy.active_tenant()
    with_provider = Generators.Tenancy.active_tenant()
    {member, _password} = Generators.Accounts.user()

    for tenant <- [without, with_provider] do
      Generators.Accounts.membership(member, tenant)

      for {channel, enabled} <- [sms: true, email: false] do
        Ash.Seed.seed!(NotificationPreference, %{
          user_id: member.id,
          tenant_id: tenant.id,
          subject: :shift_due,
          channel: channel,
          enabled: enabled
        })
      end
    end

    Process.put(:sms_off, [without.id])
    %{without: without, with_provider: with_provider, member: member}
  end

  defp told(user) do
    %{
      texted: count(fn -> receive do: ({:texted, id} -> id == user.id), after: (0 -> nil) end),
      mailed:
        count(fn ->
          receive do: ({:email, mail} -> mail.to == [{"", to_string(user.email)}]),
                  after: (0 -> nil)
        end)
    }
  end

  defp count(take, acc \\ 0) do
    case take.() do
      nil -> acc
      true -> count(take, acc + 1)
      false -> count(take, acc)
    end
  end

  @tag scenario: "accounts/FR-093/S1"
  test "an organization without the provider gets the notification by email once", ctx do
    :ok = Notification.notify(ctx.without.id, :shift_due, nil, %{})

    assert told(ctx.member) == %{texted: 0, mailed: 1}
  end

  @tag scenario: "accounts/FR-093/S2"
  test "an organization with the provider still gets it on the channel", ctx do
    :ok = Notification.notify(ctx.with_provider.id, :shift_due, nil, %{})

    assert told(ctx.member) == %{texted: 1, mailed: 0}
  end

  @tag subject: "Lagrange.Product.Declaration/available-for-raise-counts-as-no"
  test "an adapter that raises counts as unavailable" do
    Process.put(:sms_off, :not_a_list)

    assert ExUnit.CaptureLog.capture_log(fn ->
             refute Declaration.available_for?(:sms, Ecto.UUID.generate())
           end) =~ ":sms"

    assert Declaration.available_for?(:email, Ecto.UUID.generate())
  end
end
