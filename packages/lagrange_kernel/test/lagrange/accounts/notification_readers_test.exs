defmodule Lagrange.Accounts.NotificationReadersTest do
  @moduledoc """
  `accounts/FR-090/S1` and `S2`: a sender's readability answer, asked once
  per notification, decides who is told on any channel; a failing answer
  tells nobody.
  """
  # protects: a recipient who cannot read the subject is told on no channel
  # Sync: node_global -- `Declaration.load!/0` writes a persistent term
  use Lagrange.Platform.DataCase, async: false

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.InboxEntry
  alias Lagrange.Accounts.Notification
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Product.Declaration

  defmodule DealWon do
    @moduledoc false
    @behaviour Lagrange.Accounts.Notification.Sender

    @impl true
    def render(_user, %{name: name}), do: %{title: "Deal #{name} won", body: "Closed today."}

    # The test process calls `notify/5`, so the answer is read from it and
    # each call is told back to it.
    @impl true
    def readers(users, _tenant_id, _subject_ref) do
      send(self(), {:readers_asked, length(users)})

      case Process.get(:readable) do
        :raise -> raise "readability store is down"
        ids -> {:ok, Enum.filter(users, &(&1.id in ids))}
      end
    end
  end

  defmodule ReadersProduct do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Readers")
      currency(:usd)
    end

    notifications do
      subject(:deal_won, sender: Lagrange.Accounts.NotificationReadersTest.DealWon)
      channel(:in_app, adapter: Lagrange.Accounts.Notification.InApp)
    end
  end

  setup do
    on_exit(fn -> Declaration.load!() end)
    with_config(:lagrange_kernel, product: ReadersProduct)
    Declaration.load!()

    tenant = Generators.Tenancy.active_tenant()
    deal = Ash.UUID.generate()

    [first, second] =
      for _ <- 1..2 do
        {member, _password} = Generators.Accounts.user()
        Generators.Accounts.membership(member, tenant)

        for channel <- [:email, :in_app] do
          Ash.Seed.seed!(Lagrange.Accounts.NotificationPreference, %{
            user_id: member.id,
            tenant_id: tenant.id,
            subject: :deal_won,
            subject_ref: deal,
            channel: channel,
            enabled: true
          })
        end

        member
      end

    %{tenant: tenant, deal: deal, first: first, second: second}
  end

  @tag scenario: "accounts/FR-090/S1"
  test "a recipient the sender's answer leaves out gets neither the mail nor the entry", ctx do
    Process.put(:readable, [ctx.first.id])

    assert :ok = Notification.notify(ctx.tenant.id, :deal_won, ctx.deal, %{name: "Acme"}, [])

    assert_received {:readers_asked, 2}
    refute_received {:readers_asked, _}

    assert_received {:email, mail}
    assert mail.to == [{"", to_string(ctx.first.email)}]
    assert mail.subject == "Deal Acme won"
    refute_received {:email, _}

    assert [entry] = Ash.read!(InboxEntry, tenant: ctx.tenant.id, authorize?: false)
    assert entry.user_id == ctx.first.id
    assert entry.title == "Deal Acme won"
  end

  @tag scenario: "accounts/FR-090/S2"
  test "a failing answer tells nobody and logs the subject and the failure", ctx do
    Process.put(:readable, :raise)

    log =
      capture_log(fn ->
        assert :ok = Notification.notify(ctx.tenant.id, :deal_won, ctx.deal, %{name: "Acme"}, [])
      end)

    assert_received {:readers_asked, 2}
    refute_received {:email, _}
    assert Ash.read!(InboxEntry, tenant: ctx.tenant.id, authorize?: false) == []

    assert [line] = log |> String.split("\n") |> Enum.filter(&(&1 =~ ":deal_won"))
    assert line =~ "readability store is down"
  end
end
