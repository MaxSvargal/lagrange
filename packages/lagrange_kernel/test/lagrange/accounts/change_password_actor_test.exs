defmodule Lagrange.Accounts.ChangePasswordActorTest do
  @moduledoc "Only the person changes their own password (`accounts/FR-068`)."
  # protects: accounts/FR-068 -- another member, an operator or a token setting a person's password
  use Lagrange.Platform.DataCase, async: true

  alias AshAuthentication.{Info, Strategy}
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.TestSupport.Generators

  @new_password "a-new-password-entirely"

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {person, password} = Generators.Accounts.confirmed_user()
    {other, _} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(person, tenant)
    Generators.Accounts.membership(other, tenant)

    %{person: person, password: password, other: other}
  end

  defp change(person, current, actor) do
    person
    |> Ash.Changeset.for_update(
      :change_password,
      %{current_password: current, password: @new_password, password_confirmation: @new_password},
      actor: actor
    )
    |> Ash.update()
  end

  defp signs_in?(person, password) do
    match?(
      {:ok, %User{}},
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => to_string(person.email),
        "password" => password
      })
    )
  end

  @tag scenario: "accounts/FR-068/S1"
  test "the person changes it", ctx do
    assert {:ok, _person} = change(ctx.person, ctx.password, ctx.person)

    assert signs_in?(ctx.person, @new_password)
    refute signs_in?(ctx.person, ctx.password)
  end

  @tag scenario: "accounts/FR-068/S2"
  test "someone else is refused and the password stays", ctx do
    for actor <- [ctx.other, Generators.Accounts.platform_admin(), nil] do
      assert {:error, %Ash.Error.Forbidden{}} = change(ctx.person, ctx.password, actor)
    end

    assert signs_in?(ctx.person, ctx.password)
    refute signs_in?(ctx.person, @new_password)
  end
end
