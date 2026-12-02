defmodule Lagrange.Accounts.PasswordResetLinkTest do
  @moduledoc "`accounts/FR-080`: a reset link sets a password once and expires after three days."
  use Lagrange.Platform.DataCase, async: true

  alias AshAuthentication.Jwt
  alias AshAuthentication.Strategy.Password
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.TestSupport.Generators

  @three_days 3 * 24 * 60 * 60

  defp strategy, do: AshAuthentication.Info.strategy!(User, :password)

  defp reset(token, password) do
    AshAuthentication.Strategy.action(strategy(), :reset, %{
      "reset_token" => token,
      "password" => password,
      "password_confirmation" => password
    })
  end

  defp sign_in(user, password) do
    AshAuthentication.Strategy.action(strategy(), :sign_in, %{
      "email" => to_string(user.email),
      "password" => password
    })
  end

  defp new_password, do: "reset-#{System.unique_integer([:positive])}-Passphrase"

  @tag scenario: "accounts/FR-080/S1"
  test "a used link is refused the second time" do
    {user, _password} = Generators.Accounts.confirmed_user()
    {:ok, token} = Password.reset_token_for(strategy(), user)
    first = new_password()

    assert {:ok, _user} = reset(token, first)
    assert {:error, _refused} = reset(token, new_password())

    assert {:ok, signed_in} = sign_in(user, first)
    assert signed_in.id == user.id
  end

  @tag scenario: "accounts/FR-080/S2"
  test "a link issued more than three days ago is refused" do
    {user, password} = Generators.Accounts.confirmed_user()
    issued = System.system_time(:second) - @three_days - 60

    {:ok, token, _claims} =
      Jwt.token_for_user(user, %{
        "act" => to_string(strategy().resettable.password_reset_action_name),
        "iat" => issued,
        "nbf" => issued,
        "exp" => issued + @three_days
      })

    assert {:error, _refused} = reset(token, new_password())

    assert {:ok, signed_in} = sign_in(user, password)
    assert signed_in.id == user.id
  end
end
