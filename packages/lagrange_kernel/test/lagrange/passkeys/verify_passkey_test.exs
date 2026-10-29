defmodule Lagrange.Passkeys.Preparations.VerifyPasskeyTest do
  @moduledoc "The customer passkey sign-in read (`accounts/FR-028`)."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts
  alias Lagrange.Accounts.PasskeyChallenge
  alias Lagrange.Accounts.User
  alias Lagrange.Passkeys.Challenges
  alias Lagrange.Test.SoftAuthenticator
  alias Lagrange.Platform.TestSupport.Generators

  defp with_passkey do
    {user, _password} = Generators.Accounts.confirmed_user()
    soft = SoftAuthenticator.new(user_handle: user.id)
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :register, {:user_id, user.id})
    response = SoftAuthenticator.attestation(soft, challenge.challenge)
    {:ok, passkey} = Accounts.register_passkey(challenge.id, response, actor: user)
    {user, soft, passkey}
  end

  defp sign_in(soft, opts, context) do
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :sign_in)
    response = SoftAuthenticator.assertion(soft, challenge.challenge, opts)
    context = Map.merge(%{private: %{ash_authentication?: true}}, context.(challenge.id))

    User
    |> Ash.Query.new()
    |> Ash.Query.set_context(context)
    |> Ash.Query.for_read(:sign_in_with_passkey, %{challenge_id: challenge.id, response: response})
    |> Ash.read_one()
  end

  defp bound(challenge_id), do: %{passkey_session_challenge: [challenge_id]}

  @tag subject: "Lagrange.Accounts.User/valid-assertion-admits-owner-token"
  test "a valid assertion admits its owner with a token and records the use" do
    {user, soft, passkey} = with_passkey()

    assert {:ok, %User{id: id, __metadata__: %{token: token}}} =
             sign_in(soft, [sign_count: 7], &bound/1)

    assert id == user.id
    assert is_binary(token)

    stored = Ash.get!(Lagrange.Accounts.Passkey, passkey.id, authorize?: false)
    assert stored.sign_count == 7
    assert %DateTime{} = stored.last_used_at
  end

  @tag subject: "Lagrange.Accounts.User/assertion-user-handle-names-another"
  test "an assertion whose user handle names another account admits nobody" do
    {_user, soft, _passkey} = with_passkey()
    {other, _password} = Generators.Accounts.confirmed_user()

    assert {:error, _refused} =
             sign_in(soft, [user_handle: SoftAuthenticator.user_handle(other.id)], &bound/1)
  end

  @tag subject: "Lagrange.Accounts.User/challenge-bound-browser-session-admits"
  test "a challenge not bound to this browser's session admits nobody" do
    {_user, soft, _passkey} = with_passkey()

    assert {:error, _refused} =
             sign_in(soft, [], fn _id -> %{passkey_session_challenge: Ecto.UUID.generate()} end)

    assert {:error, _refused} = sign_in(soft, [], fn _id -> %{passkey_session_challenge: nil} end)
    assert {:error, _refused} = sign_in(soft, [], fn _id -> %{} end)

    assert {:ok, %User{}} =
             sign_in(soft, [], &%{passkey_session_challenge: [Ecto.UUID.generate(), &1]})
  end

  @tag subject: "Lagrange.Accounts.User/counter-goes-backwards-reported-kept"
  test "a counter that goes backwards is reported, kept at its high mark, and admitted" do
    {user, soft, _passkey} = with_passkey()

    ref =
      :telemetry_test.attach_event_handlers(self(), [[:lagrange, :passkeys, :counter_regressed]])

    assert {:ok, %User{}} = sign_in(soft, [sign_count: 9], &bound/1)
    assert {:ok, %User{id: id}} = sign_in(soft, [sign_count: 3], &bound/1)
    assert id == user.id

    assert_received {[:lagrange, :passkeys, :counter_regressed], ^ref, %{stored: 9, presented: 3},
                     _meta}
  end
end
