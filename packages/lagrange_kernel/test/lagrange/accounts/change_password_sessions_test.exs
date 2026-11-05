defmodule Lagrange.Accounts.ChangePasswordSessionsTest do
  @moduledoc """
  Changing one's own password ends the person's other sessions, in every
  organization, and keeps the one that made the change (`accounts/FR-065`).
  """
  # protects: accounts/FR-065 -- a password change that signs the caller out, or leaves another session of the person signed in
  use Lagrange.Platform.DataCase, async: true

  alias AshAuthentication.{Info, Strategy}
  alias AshAuthentication.Plug.Helpers
  alias Lagrange.Accounts.{BoundSession, BoundSessions, User}
  alias Lagrange.Platform.TestSupport.Generators

  @new_password "a-new-password-entirely"

  setup do
    o1 = Generators.Tenancy.active_tenant()
    o2 = Generators.Tenancy.active_tenant()
    {user, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(user, o1)
    Generators.Accounts.membership(user, o2)

    first = sign_in(user, password)
    second = sign_in(user, password)
    :ok = BoundSessions.bound(user, o1.id, first, nil)
    :ok = BoundSessions.bound(user, o2.id, second, nil)

    %{user: user, password: password, o1: o1, o2: o2, first: first, second: second}
  end

  defp sign_in(user, password) do
    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => user.email,
        "password" => password
      })

    signed_in.__metadata__.token
  end

  defp signs_in?(token) do
    match?(
      {:ok, _},
      Helpers.authenticate_resource_from_session(User, %{"user_token" => token}, User, [])
    )
  end

  defp bound?(tenant, token) do
    {:ok, jti} = BoundSessions.jti(token)

    BoundSession
    |> Ash.Query.for_read(:by_jti, %{jti: jti}, Lagrange.Scope.system_opts(tenant.id))
    |> Ash.read_one!()
    |> is_struct()
  end

  defp change(user, current, token) do
    user
    |> Ash.Changeset.for_update(
      :change_password,
      %{
        current_password: current,
        password: @new_password,
        password_confirmation: @new_password,
        session_token: token
      },
      authorize?: false
    )
    |> Ash.update()
  end

  @tag scenario: "accounts/FR-065/S1"
  test "the other sessions end, this one stays", ctx do
    assert {:ok, _user} = change(ctx.user, ctx.password, ctx.first)

    refute signs_in?(ctx.second), "the other session still signs in"
    refute bound?(ctx.o2, ctx.second)
    assert signs_in?(ctx.first), "the session that changed the password was ended"
    assert bound?(ctx.o1, ctx.first)
  end

  @tag scenario: "accounts/FR-065/S2"
  test "a wrong current password changes nothing", ctx do
    assert {:error, %Ash.Error.Forbidden{errors: [refusal]}} =
             change(ctx.user, "not-the-password", ctx.first)

    assert %AshAuthentication.Errors.AuthenticationFailed{field: :current_password} = refusal

    assert signs_in?(ctx.first)
    assert signs_in?(ctx.second)
    assert bound?(ctx.o1, ctx.first)
    assert bound?(ctx.o2, ctx.second)
    assert sign_in(ctx.user, ctx.password)
  end
end
