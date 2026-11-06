defmodule Lagrange.Accounts.SignInPasswordPolicyTest do
  @moduledoc "A new password is judged by the product for each organization (`accounts/FR-061`)."
  # protects: a password one of the person's organizations refuses being set anyway
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias AshAuthentication.{Info, Strategy}
  alias AshAuthentication.Strategy.Password
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    first = Generators.Tenancy.active_tenant()
    second = Generators.Tenancy.active_tenant()
    {person, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(person, first)
    Generators.Accounts.membership(person, second)

    %{first: first, second: second, person: person, password: password}
  end

  defp strategy, do: Info.strategy!(User, :password)

  defp change_password(person, current, new) do
    person
    |> Ash.Changeset.for_update(
      :change_password,
      %{current_password: current, password: new, password_confirmation: new},
      authorize?: false
    )
    |> Ash.update()
  end

  defp reset(person, new) do
    {:ok, reset_token} = Password.reset_token_for(strategy(), person)

    Strategy.action(strategy(), :reset, %{
      "reset_token" => reset_token,
      "password" => new,
      "password_confirmation" => new
    })
  end

  defp signs_in?(person, password) do
    match?(
      {:ok, %User{}},
      Strategy.action(strategy(), :sign_in, %{
        "email" => to_string(person.email),
        "password" => password
      })
    )
  end

  defp password_message({:error, %{errors: errors}}),
    do: Enum.find_value(errors, &(Map.get(&1, :field) == :password && &1.message))

  defp password_message(_result), do: nil

  @tag scenario: "accounts/FR-061/S1"
  test "a password one organization refuses is not set", ctx do
    Authority.sign_in(ctx.second.id, :judge_password, 12)

    refused = change_password(ctx.person, ctx.password, "ten chars!")

    assert password_message(refused) =~ "at least 12 characters"
    assert signs_in?(ctx.person, ctx.password)
    refute signs_in?(ctx.person, "ten chars!")

    assert {:ok, _person} = change_password(ctx.person, ctx.password, "twelve chars!")
    assert signs_in?(ctx.person, "twelve chars!")
  end

  @tag subject: "Lagrange.Accounts.User.Changes.JudgePassword/reset-judged-by-same-organizations"
  test "a reset is judged by the same organizations", ctx do
    Authority.sign_in(ctx.first.id, :judge_password, 12)

    assert password_message(reset(ctx.person, "ten chars!")) =~ "at least 12 characters"
    assert signs_in?(ctx.person, ctx.password)

    assert {:ok, _person} = reset(ctx.person, "twelve chars!")
    assert signs_in?(ctx.person, "twelve chars!")
  end

  @tag subject:
         "Lagrange.Accounts.User.Changes.JudgePassword/another-organization-rule-stays-inside"
  test "another organization's rule does not reach a person outside it", ctx do
    other = Generators.Tenancy.active_tenant()
    Authority.sign_in(other.id, :judge_password, 40)

    assert {:ok, _person} = change_password(ctx.person, ctx.password, "ten chars!")
    assert signs_in?(ctx.person, "ten chars!")
  end
end
