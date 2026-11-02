defmodule Lagrange.Accounts.PasskeyTest do
  @moduledoc "A customer's own passkeys, and nobody else's (`accounts/FR-029`)."
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Passkey
  alias Lagrange.Accounts.PasskeyChallenge
  alias Lagrange.Passkeys.Challenges
  alias Lagrange.Test.SoftAuthenticator
  alias Lagrange.Platform.TestSupport.Generators

  defp add(user, authenticator \\ nil) do
    authenticator = authenticator || SoftAuthenticator.new(user_handle: user.id)
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :register, {:user_id, user.id})
    response = SoftAuthenticator.attestation(authenticator, challenge.challenge)
    Accounts.register_passkey(challenge.id, response, actor: user)
  end

  @tag subject: "Lagrange.Accounts/person-adds-renames-removes-passkey"
  test "a person adds, renames and removes a passkey" do
    {user, _} = Generators.Accounts.confirmed_user()

    assert {:ok, passkey} = add(user)
    assert passkey.user_id == user.id
    assert passkey.name =~ ~r/^Passkey, \d+ \w+ \d{4}$/
    assert [%{id: id}] = Accounts.my_passkeys!(actor: user)
    assert id == passkey.id

    assert {:ok, %{name: "Laptop"}} = Accounts.rename_passkey(passkey, "  Laptop ", actor: user)
    assert :ok = Accounts.remove_passkey(passkey, actor: user)
    assert Accounts.my_passkeys!(actor: user) == []
  end

  @tag subject: "Lagrange.Accounts/adding-passkey-mails-account-address"
  test "adding a passkey mails the account's address" do
    {user, _} = Generators.Accounts.confirmed_user()
    assert {:ok, _passkey} = add(user)

    assert_enqueued(
      worker: Lagrange.Accounts.IdentityMail,
      args: %{"to" => [to_string(user.email)], "subject" => "A passkey was added to your account"}
    )
  end

  @tag subject: "Lagrange.Accounts/known-authenticator-named-after-itself"
  test "a known authenticator is named after itself" do
    {user, _} = Generators.Accounts.confirmed_user()
    aaguid = Base.decode16!("08987058CADC4B81B6E130DE50DCBE96")
    authenticator = SoftAuthenticator.new(user_handle: user.id, aaguid: aaguid)

    assert {:ok, %{name: "Windows Hello"}} = add(user, authenticator)
  end

  @tag subject: "Lagrange.Accounts/another-person-passkey-reach-action"
  property "another person's passkey is out of reach for every action" do
    {owner, _} = Generators.Accounts.confirmed_user()
    {:ok, passkey} = add(owner)

    check all(_ <- constant(nil), max_runs: 3) do
      {other, _} = Generators.Accounts.confirmed_user()

      assert Accounts.my_passkeys!(actor: other) == []

      assert {:error, %Ash.Error.Forbidden{}} =
               Accounts.rename_passkey(passkey, "Mine", actor: other)

      assert {:error, %Ash.Error.Forbidden{}} = Accounts.remove_passkey(passkey, actor: other)
      assert Ash.read!(Passkey, actor: other) == []
    end

    assert %{name: name} = Ash.get!(Passkey, passkey.id, authorize?: false)
    assert name == passkey.name
  end

  @tag subject: "Lagrange.Accounts/credential-id-held-once"
  test "a credential id is held once" do
    {user, _} = Generators.Accounts.confirmed_user()
    {other, _} = Generators.Accounts.confirmed_user()
    authenticator = SoftAuthenticator.new(user_handle: user.id)
    {:ok, _} = add(user, authenticator)

    assert {:error, _} = add(user, authenticator)

    assert {:error, _} =
             add(other, %{authenticator | user_handle: SoftAuthenticator.user_handle(other.id)})

    assert [_one] = Ash.read!(Passkey, authorize?: false)
  end

  @tag subject: "Lagrange.Accounts/registration-against-spent-another-person"
  test "a registration against a spent or another person's challenge is refused" do
    {user, _} = Generators.Accounts.confirmed_user()
    {other, _} = Generators.Accounts.confirmed_user()
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :register, {:user_id, other.id})
    response = SoftAuthenticator.attestation(SoftAuthenticator.new(), challenge.challenge)

    assert {:error, %Ash.Error.Invalid{}} =
             Accounts.register_passkey(challenge.id, response, actor: user)
  end

  @tag subject: "Lagrange.Accounts/registration-another-origin-refused"
  test "a registration from another origin is refused" do
    {user, _} = Generators.Accounts.confirmed_user()
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :register, {:user_id, user.id})

    response =
      SoftAuthenticator.attestation(SoftAuthenticator.new(), challenge.challenge,
        origin: "https://tenant.example.test",
        rp_id: "tenant.example.test"
      )

    assert {:error, %Ash.Error.Invalid{}} =
             Accounts.register_passkey(challenge.id, response, actor: user)
  end

  @tag subject: "Lagrange.Accounts/studio-account-gets-passkey"
  test "a studio account gets no passkey" do
    {user, _} = Generators.Accounts.confirmed_user()
    studio = Ash.Seed.update!(user, %{operator_id: Ecto.UUID.generate()})

    assert {:error, %Ash.Error.Forbidden{}} = add(studio)
    assert Ash.read!(Passkey, authorize?: false) == []
  end

  describe "the old challenge cookie" do
    @secret String.duplicate("s", 64)

    defp sign_in_holding(ids) do
      signed =
        Plug.Test.conn(:post, "/")
        |> Map.put(:secret_key_base, @secret)
        |> Plug.Conn.put_resp_cookie("_axonn_passkey", ids, sign: true)

      strategy = AshAuthentication.Info.strategy!(Lagrange.Accounts.User, :passkey)

      Plug.Test.conn(:post, "/", %{"challengeId" => hd(ids), "credential" => %{}})
      |> Plug.Test.put_req_cookie("_axonn_passkey", signed.resp_cookies["_axonn_passkey"].value)
      |> Map.put(:secret_key_base, @secret)
      |> Lagrange.Passkeys.Strategy.Plug.sign_in(strategy)
    end

    defp named(name) do
      LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
        :product => Lagrange.Platform.Test.NamedProduct.named(name)
      })
    end

    @tag subject: "Lagrange.Passkeys.Strategy.Plug.sign_in/2/forgets-the-old-cookie"
    test "signing in forgets it, whichever challenges remain" do
      named("Acme")

      for ids <- [["a"], ["a", "b"]] do
        conn = sign_in_holding(ids)
        assert conn.resp_cookies["_axonn_passkey"].max_age == 0
      end
    end

    @tag subject: "Lagrange.Passkeys.Strategy.Plug.sign_in/2/keeps-a-product-own-cookie"
    test "a product whose own cookie has that name keeps what remains" do
      named("Axonn")

      refute sign_in_holding(["a", "b"]).resp_cookies["_axonn_passkey"].max_age == 0
    end
  end
end
