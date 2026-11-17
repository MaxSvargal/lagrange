defmodule Lagrange.Accounts.LocaleTest do
  @moduledoc """
  A person has a language, from a closed set, and changes
  only their own.

  The set is asserted exactly against the fixture product's declaration:
  English, then what it declares.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Locale
  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Platform.TestSupport.Generators

  @tag subject: "Lagrange.Accounts/set-languages-exactly-english-russian"
  test "the set of languages is English and the declared ones, each with a name" do
    declared = Lagrange.Platform.Test.FixtureProduct |> Lagrange.Product.Info.locales()
    assert Locale.values() == [:en | Enum.map(declared, & &1.code)]

    for value <- Locale.values() do
      assert is_binary(Locale.label(value)) and Locale.label(value) != "",
             "#{inspect(value)} has no label, so a language picker would show an identifier"
    end

    assert Locale.label(:en) == "English"
    # "Russian" in Russian
    assert Locale.label(:ru) == "\u{0420}\u{0443}\u{0441}\u{0441}\u{043A}\u{0438}\u{0439}"
  end

  @tag subject: "Lagrange.Accounts/registration-takes-request-language"
  test "a registration takes the language the request was rendered in" do
    Locale.put_current(:ru)
    {user, _password} = Generators.Accounts.user()

    assert user.locale == :ru
  end

  @tag subject: "Lagrange.Accounts/account-existed-before-column-reads"
  test "an account that existed before the column reads English" do
    id = Ecto.UUID.generate()

    # The row a pre-migration account is: inserted without `locale`, so the
    # database default is what fills it -- which is the backfill claim.
    Repo.query!(
      "INSERT INTO users (id, email, hashed_password) VALUES ($1, $2, 'x')",
      [Ecto.UUID.dump!(id), "old-#{System.unique_integer([:positive])}@example.test"]
    )

    user = Ash.get!(Accounts.User, id, authorize?: false)
    assert user.locale == :en
  end

  @tag subject: "Lagrange.Accounts/new-account-reads-english-until"
  test "a new account reads English until something says otherwise" do
    {user, _password} = Generators.Accounts.user()
    assert user.locale == :en
  end

  @tag subject: "Lagrange.Accounts/person-sets-their-language-reads"
  test "a person sets their own language and reads it back" do
    {user, _password} = Generators.Accounts.user()

    assert {:ok, changed} = Accounts.change_locale(user, :ru, actor: user)
    assert changed.locale == :ru
    assert Ash.get!(Accounts.User, user.id, actor: user).locale == :ru
  end

  @tag subject: "Lagrange.Accounts/language-outside-set-refused-stored"
  test "a language outside the set is refused, not stored" do
    {user, _password} = Generators.Accounts.user()

    assert {:error, %Ash.Error.Invalid{}} = Accounts.change_locale(user, :pt, actor: user)
    assert Ash.get!(Accounts.User, user.id, actor: user).locale == :en
  end

  @tag subject: "Lagrange.Accounts/nobody-changes-another-person-language"
  test "nobody changes another person's language" do
    {user, _password} = Generators.Accounts.user()
    {other, _password} = Generators.Accounts.user()

    assert {:error, %Ash.Error.Forbidden{}} = Accounts.change_locale(user, :ru, actor: other)
    assert Ash.get!(Accounts.User, user.id, actor: user).locale == :en
  end

  @tag subject: "Lagrange.Accounts/change-actor-refused"
  test "a change with no actor is refused" do
    {user, _password} = Generators.Accounts.user()
    assert {:error, %Ash.Error.Forbidden{}} = Accounts.change_locale(user, :ru)
  end
end
