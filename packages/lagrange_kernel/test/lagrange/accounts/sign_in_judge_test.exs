defmodule Lagrange.Accounts.SignInJudgeTest do
  @moduledoc "A password sign-in is judged by each of the person's organizations (`accounts/FR-070`)."
  # protects: a password a tightened rule refuses still binding, or a broken judge locking members out
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias AshAuthentication.{Info, Strategy}
  alias Lagrange.Accounts
  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.PasskeyChallenge
  alias Lagrange.Accounts.User
  alias Lagrange.Passkeys.Challenges
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Test.SoftAuthenticator

  @ten "ten chars!"
  @fourteen "fourteen chars"

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    o = Generators.Tenancy.active_tenant()
    q = Generators.Tenancy.active_tenant()
    {person, @ten} = Generators.Accounts.confirmed_user(password: @ten)
    Generators.Accounts.membership(person, o)
    Generators.Accounts.membership(person, q)

    %{o: o.id, q: q.id, person: person}
  end

  defp password_sign_in(person, password) do
    Strategy.action(Info.strategy!(User, :password), :sign_in, %{
      "email" => to_string(person.email),
      "password" => password
    })
  end

  defp passkey_sign_in(person) do
    soft = SoftAuthenticator.new(user_handle: person.id)
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :register, {:user_id, person.id})
    response = SoftAuthenticator.attestation(soft, challenge.challenge)
    {:ok, _passkey} = Accounts.register_passkey(challenge.id, response, actor: person)

    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :sign_in)
    response = SoftAuthenticator.assertion(soft, challenge.challenge)

    User
    |> Ash.Query.new()
    |> Ash.Query.set_context(%{
      private: %{ash_authentication?: true},
      passkey_session_challenge: [challenge.id]
    })
    |> Ash.Query.for_read(:sign_in_with_passkey, %{challenge_id: challenge.id, response: response})
    |> Ash.read_one()
  end

  defp change_password(person, current, new) do
    person
    |> Ash.Changeset.for_update(
      :change_password,
      %{current_password: current, password: new, password_confirmation: new},
      authorize?: false
    )
    |> Ash.update()
  end

  defp holds(person) do
    {:ok, memberships} = Accounts.memberships_for_user(person.id, authorize?: false)
    for %{password_held_at: %DateTime{}, tenant_id: tenant_id} <- memberships, do: tenant_id
  end

  @tag scenario: "accounts/FR-070/S1"
  test "a rule tightened after the password was set sends the person to set a new one", ctx do
    Authority.sign_in(ctx.o, :judge_password, 12)
    Authority.sign_in(ctx.q, :judge_password, 11)

    assert {:ok, person} = password_sign_in(ctx.person, @ten)
    assert Binding.verify(person, ctx.o) == {:error, :password_change_required}
    assert Enum.sort(holds(person)) == Enum.sort([ctx.o, ctx.q])

    assert {:ok, person} = change_password(person, @ten, @fourteen)

    assert holds(person) == []
    assert Binding.verify(person, ctx.o) == :ok
    assert Binding.verify(person, ctx.q) == :ok
  end

  @tag scenario: "accounts/FR-070/S2"
  test "a passkey sign-in is not judged", ctx do
    Authority.sign_in(ctx.o, :judge_password, 12)

    assert {:ok, %User{} = person} = passkey_sign_in(ctx.person)

    assert Binding.verify(person, ctx.o) == :ok
    assert Authority.judge_calls(ctx.o) == []
    assert holds(person) == []
  end

  @tag scenario: "accounts/FR-070/S3"
  test "a judge that raises at sign-in is logged and holds nothing", ctx do
    Authority.sign_in(ctx.o, :judge_password, :raise)

    log =
      capture_log(fn ->
        assert {:ok, person} = password_sign_in(ctx.person, @ten)
        assert Binding.verify(person, ctx.o) == :ok
      end)

    assert log =~ "judge_password refused in organization #{ctx.o}"
    assert holds(ctx.person) == []
  end
end
