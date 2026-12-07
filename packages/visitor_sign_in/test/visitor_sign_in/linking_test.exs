defmodule VisitorSignIn.LinkingTest do
  # protects: an identity joins an existing account only by a verified, equal email
  use ExUnit.Case, async: true

  alias VisitorSignIn.Linking

  defmodule Accounts do
    @behaviour VisitorSignIn.Linking

    def start,
      do:
        Agent.start_link(fn ->
          %{
            accounts: %{"acct-1" => %{email: "ann@example.com", verified?: true}},
            identities: %{}
          }
        end)

    @impl true
    def by_identity(pid, provider, subject),
      do: Agent.get(pid, &Map.fetch(&1.identities, {provider, subject}))

    @impl true
    def by_verified_email(pid, email) do
      Agent.get(pid, fn state ->
        Enum.find_value(state.accounts, :error, fn {id, a} ->
          a.verified? and a.email == email and {:ok, id}
        end)
      end)
    end

    @impl true
    def create(pid, identity) do
      id = "acct-#{System.unique_integer([:positive])}"

      Agent.update(pid, fn state ->
        state
        |> put_in([:accounts, id], %{email: identity.email, verified?: identity.email_verified?})
        |> put_in([:identities, {identity.provider, identity.subject}], id)
      end)

      {:ok, id}
    end

    @impl true
    def link(pid, account, identity) do
      Agent.update(
        pid,
        &put_in(&1, [:identities, {identity.provider, identity.subject}], account)
      )

      {:ok, account}
    end
  end

  setup do
    {:ok, pid} = Accounts.start()
    %{accounts: {Accounts, pid}, pid: pid}
  end

  @tag scenario: "accounts/FR-101/S1"
  test "an unverified email does not take an account", %{accounts: accounts, pid: pid} do
    identity = %{
      provider: :other,
      subject: "x1",
      email: "ann@example.com",
      email_verified?: false,
      name: nil
    }

    before = Agent.get(pid, & &1.accounts["acct-1"])

    assert {:ok, account, :created} = Linking.resolve(identity, accounts)
    refute account == "acct-1"
    assert Agent.get(pid, & &1.accounts["acct-1"]) == before

    refute Agent.get(
             pid,
             &(Map.has_key?(&1.identities, {:other, "x1"}) and
                 &1.identities[{:other, "x1"}] == "acct-1")
           )
  end

  @tag scenario: "accounts/FR-101/S2"
  test "a verified email joins", %{accounts: accounts} do
    identity = %{
      provider: :google,
      subject: "g1",
      email: "Ann@Example.com",
      email_verified?: true,
      name: "Ann"
    }

    assert {:ok, "acct-1", :joined} = Linking.resolve(identity, accounts)
    assert {:ok, "acct-1", :known} = Linking.resolve(identity, accounts)
  end

  test "a signed-in visitor links another identity, not one of another account", %{
    accounts: accounts
  } do
    telegram = %{
      provider: :telegram,
      subject: "42",
      email: nil,
      email_verified?: false,
      name: "Ann"
    }

    assert {:ok, other, :created} = Linking.resolve(telegram, accounts)

    assert {:error, :taken} = Linking.link("acct-1", telegram, accounts)
    assert {:ok, ^other} = Linking.link(other, telegram, accounts)

    mail = %{
      provider: :mail_link,
      subject: "b@example.com",
      email: "b@example.com",
      email_verified?: true,
      name: nil
    }

    assert {:ok, "acct-1"} = Linking.link("acct-1", mail, accounts)
    assert {:ok, "acct-1", :known} = Linking.resolve(mail, accounts)
  end
end
