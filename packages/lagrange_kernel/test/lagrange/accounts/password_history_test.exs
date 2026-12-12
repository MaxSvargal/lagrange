defmodule Lagrange.Accounts.PasswordHistoryTest do
  @moduledoc "The judge sees the person and the product is told when a password is set (`accounts/FR-069`)."
  # protects: a product's password history missing a set, or a reused password accepted
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias AshAuthentication.{Info, Strategy}
  alias AshAuthentication.Strategy.Password
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.Test.HistoryAuthority
  alias Lagrange.Platform.Test.HistoryAuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  @a "first password A"
  @b "second password B"
  @c "third password C"

  setup_all do
    Authority.start()
    HistoryAuthority.start()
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

  defp member(password) do
    {person, ^password} = Generators.Accounts.confirmed_user(password: password)
    Generators.Accounts.membership(person, Generators.Tenancy.active_tenant())
    person
  end

  @tag scenario: "accounts/FR-069/S1"
  test "a reused password is refused" do
    with_config(:lagrange_kernel, product: HistoryAuthorityProduct)
    person = member(@a)
    {:ok, person} = change_password(person, @a, @b)
    {:ok, person} = change_password(person, @b, @c)
    assert length(HistoryAuthority.history(person)) == 3

    refused = change_password(person, @c, @a)

    assert password_message(refused) =~ "was used recently"
    assert signs_in?(person, @c)
    refute signs_in?(person, @a)
  end

  @tag scenario: "accounts/FR-069/S2"
  test "a failed notice rolls the reset back" do
    with_config(:lagrange_kernel, product: HistoryAuthorityProduct)
    person = member(@a)
    HistoryAuthority.fail_sets(person)

    assert password_message(reset(person, @b))
    assert signs_in?(person, @a)
    refute signs_in?(person, @b)
  end

  @tag scenario: "accounts/FR-069/S3"
  test "an authority with only the two-argument judge is asked as before" do
    with_config(:lagrange_kernel, product: AuthorityProduct)
    first = Generators.Tenancy.active_tenant()
    second = Generators.Tenancy.active_tenant()
    {person, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(person, first)
    Generators.Accounts.membership(person, second)

    assert {:ok, _person} = change_password(person, password, @b)

    assert Authority.judge_calls(first.id) == [@b]
    assert Authority.judge_calls(second.id) == [@b]
  end
end
