defmodule Lagrange.Accounts.PasswordChangeEndsSessionsTest do
  @moduledoc """
  A new password ends every session the account held before it
  (`accounts/FR-026`), on the reset and the change alike. Each test signs
  in, changes the password, and presents the earlier session token the way
  a request does.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: EEF-CVE-2026-110826, sessions outlived a non-atomic password change

  alias AshAuthentication.{Info, Strategy}
  alias AshAuthentication.Plug.Helpers
  alias AshAuthentication.Strategy.Password
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.TestSupport.Generators

  @new_password "a-new-password-entirely"

  defp sign_in(user, password) do
    {:ok, signed_in} =
      Strategy.action(strategy(), :sign_in, %{"email" => user.email, "password" => password})

    signed_in.__metadata__.token
  end

  defp authenticates?(token) do
    match?(
      {:ok, _},
      Helpers.authenticate_resource_from_session(User, %{"user_token" => token}, User, [])
    )
  end

  defp strategy, do: Info.strategy!(User, :password)

  @tag subject: "Lagrange.Accounts.User/reset-ends-earlier-sessions"
  test "accounts/FR-026: a password reset ends the sessions held before it" do
    {user, password} = Generators.Accounts.confirmed_user()
    earlier = sign_in(user, password)
    assert authenticates?(earlier)

    {:ok, reset_token} = Password.reset_token_for(strategy(), user)

    {:ok, reset} =
      Strategy.action(strategy(), :reset, %{
        "reset_token" => reset_token,
        "password" => @new_password,
        "password_confirmation" => @new_password
      })

    refute authenticates?(earlier), "a session from before the reset still authenticates"
    assert authenticates?(reset.__metadata__.token), "the reset's own session was ended"
  end

  @tag subject: "Lagrange.Accounts.User/password-change-ends-earlier-sessions"
  test "a password change ends the sessions held before it" do
    {user, password} = Generators.Accounts.confirmed_user()
    earlier = sign_in(user, password)
    assert authenticates?(earlier)

    user
    |> Ash.Changeset.for_update(
      :change_password,
      %{
        current_password: password,
        password: @new_password,
        password_confirmation: @new_password
      },
      authorize?: false
    )
    |> Ash.update!()

    refute authenticates?(earlier), "a session from before the change still authenticates"
  end
end
