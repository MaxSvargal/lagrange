defmodule MyApp.Billing.SubscriberIsolationTest do
  use MyApp.DataCase, async: true

  alias MyApp.Billing.{Charge, Notice, Subscription, Subscriptions}

  test "one subscriber cannot read or change another's billing" do
    {ours, our_subscriber} = member("ours")
    {_theirs, their_subscriber} = member("theirs")
    {:ok, _ours} = Subscriptions.open(our_subscriber)
    {:ok, theirs} = Subscriptions.open(their_subscriber)

    seed!(Notice, %{
      subscriber_id: their_subscriber,
      kind: :failed,
      text: "Theirs",
      link: "/billing"
    })

    seed!(Charge, %{
      subscription_id: theirs.id,
      subscriber_id: their_subscriber,
      kind: :first,
      plan: "pro",
      period_start: ~U[2026-01-01 00:00:00Z],
      provider: "fake",
      amount: 100,
      currency: "USD"
    })

    assert [%{subscriber_id: ^our_subscriber}] = Ash.read!(Subscription, actor: ours)
    assert {:error, _not_found} = Ash.get(Subscription, theirs.id, actor: ours)
    assert [] = Ash.read!(Charge, actor: ours)
    assert [] = Ash.read!(Notice, actor: ours)

    assert {:error, %Ash.Error.Forbidden{}} =
             theirs
             |> Ash.Changeset.for_update(:advance, %{plan: "free"}, actor: ours)
             |> Ash.update()

    assert Ash.get!(Subscription, theirs.id, authorize?: false).plan == nil
  end

  defp user(name) do
    seed!(MyApp.Accounts.User, %{
      email: "#{name}-#{System.unique_integer([:positive])}@example.com",
      hashed_password: Bcrypt.hash_pwd_salt("a password of theirs")
    })
  end

  defp member(name) do
    user = user(name)
    # template: if organizations?
    organization = seed!(MyApp.Accounts.Organization, %{name: name})

    seed!(MyApp.Accounts.Membership, %{
      user_id: user.id,
      organization_id: organization.id,
      role: "owner"
    })

    {user, organization.id}
    # template: else
    {user, user.id}
    # template: end
  end
end
