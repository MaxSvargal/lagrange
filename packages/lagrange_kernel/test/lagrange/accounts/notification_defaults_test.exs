defmodule Lagrange.Accounts.NotificationDefaultsTest do
  @moduledoc """
  `accounts/FR-092/S1` to `S4` and `accounts/FR-094/S2`: a subject's declared
  default channels tell a person with no answer on each of them, an answer
  decides its own channel only, and no record is written for the person.
  """
  # protects: a declared default channel tells a person who has not answered on it
  # Sync: node_global -- `Declaration.load!/0` writes a persistent term
  use Lagrange.Platform.DataCase, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.Notification
  alias Lagrange.Accounts.NotificationPreference
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Product.Declaration

  defmodule Pager do
    @moduledoc false
    @behaviour Lagrange.Accounts.Notification.Channel

    # Delivery runs in the process that notifies, so each alert is told back to it.
    @impl true
    def deliver(%{address: user_id}, _description, _opts) do
      send(self(), {:paged, user_id})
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

  defmodule DefaultsProduct do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Defaults")
      currency(:usd)
    end

    notifications do
      subject(:shift_due,
        sender: Lagrange.Accounts.NotificationDefaultsTest.Shift,
        default: [:pager, :email]
      )

      subject(:report_ready,
        sender: Lagrange.Accounts.NotificationDefaultsTest.Shift,
        default: [:pager]
      )

      channel(:pager, adapter: Lagrange.Accounts.NotificationDefaultsTest.Pager)
    end
  end

  setup do
    on_exit(fn -> Declaration.load!() end)
    with_config(:lagrange_kernel, product: DefaultsProduct)
    Declaration.load!()

    tenant = Generators.Tenancy.active_tenant()
    %{tenant: tenant, member: member(tenant)}
  end

  defp member(tenant) do
    {member, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(member, tenant)
    member
  end

  defp notify(ctx, subject), do: :ok = Notification.notify(ctx.tenant.id, subject, nil, %{})

  defp told(user) do
    paged = receive_all(fn -> receive do: ({:paged, id} -> id), after: (0 -> nil) end)
    mailed = receive_all(fn -> receive do: ({:email, mail} -> mail.to), after: (0 -> nil) end)

    %{
      paged: Enum.count(paged, &(&1 == user.id)),
      mailed: Enum.count(mailed, &(&1 == [{"", to_string(user.email)}]))
    }
  end

  defp receive_all(take, acc \\ []) do
    case take.() do
      nil -> acc
      value -> receive_all(take, [value | acc])
    end
  end

  defp records(ctx, user) do
    {:ok, answers} =
      Lagrange.Accounts.notification_answers_of(user.id, ctx.tenant.id, :shift_due, nil,
        authorize?: false
      )

    answers
  end

  @tag scenario: "accounts/FR-092/S1"
  test "a member with no answer is told on both default channels and gets no record", ctx do
    notify(ctx, :shift_due)

    assert told(ctx.member) == %{paged: 1, mailed: 1}
    assert records(ctx, ctx.member) == []
  end

  @tag scenario: "accounts/FR-092/S2"
  test "an answer off on email decides email only", ctx do
    Ash.Seed.seed!(NotificationPreference, %{
      user_id: ctx.member.id,
      tenant_id: ctx.tenant.id,
      subject: :shift_due,
      channel: :email,
      enabled: false
    })

    notify(ctx, :shift_due)

    assert told(ctx.member) == %{paged: 1, mailed: 0}
  end

  @tag scenario: "accounts/FR-092/S3"
  test "a member who joins later gets the default", ctx do
    later = member(ctx.tenant)

    notify(ctx, :shift_due)

    assert told(later) == %{paged: 1, mailed: 1}
    assert records(ctx, later) == []
  end

  @tag scenario: "accounts/FR-092/S4"
  test "the platform's boolean default still goes by email only", ctx do
    assert ctx.member.id in Enum.map(
             Notification.recipients(ctx.tenant.id, :payment_due, nil),
             & &1.id
           )

    assert Notification.channels(ctx.member.id, ctx.tenant.id, :payment_due, nil) == [
             {:email, nil}
           ]
  end

  @tag scenario: "accounts/FR-094/S2"
  test "a declaration alone puts a subject on a channel and not on email", ctx do
    notify(ctx, :report_ready)

    assert told(ctx.member) == %{paged: 1, mailed: 0}
  end
end
