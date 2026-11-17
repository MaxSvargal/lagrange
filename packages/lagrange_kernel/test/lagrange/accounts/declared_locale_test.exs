defmodule Lagrange.Accounts.DeclaredLocaleTest do
  @moduledoc "A product's declared languages are the set a person reads (`accounts/FR-010`)."
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Locale
  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Platform.TestSupport.Generators

  defmodule Declared do
    use Lagrange.Product

    identity do
      name("Declared")
      currency(:usd)
    end

    locales do
      locale(:ru,
        name: "\u{0420}\u{0443}\u{0441}\u{0441}\u{043A}\u{0438}\u{0439}",
        english: "Russian"
      )

      locale(:zh, name: "中文", english: "Chinese")
    end
  end

  defmodule EnglishOnly do
    use Lagrange.Product

    identity do
      name("English only")
      currency(:usd)
    end
  end

  @tag scenario: "accounts/FR-010/S5"
  test "a declared language is a value, labelled in itself" do
    with_config(:lagrange_kernel, product: Declared)

    assert Locale.values() == [:en, :ru, :zh]

    assert Enum.map(Locale.values(), &Locale.label/1) == [
             "English",
             "\u{0420}\u{0443}\u{0441}\u{0441}\u{043A}\u{0438}\u{0439}",
             "中文"
           ]

    assert Locale.match("zh") == {:ok, :zh}
    assert Lagrange.Config.locale_name("zh", :english) == "Chinese"
    assert Lagrange.Config.locale_name(:pt, :english) == nil
  end

  @tag scenario: "accounts/FR-010/S6"
  test "a stored language the product stopped declaring reads as English" do
    {user, _password} = Generators.Accounts.user()
    assert {:ok, _} = Accounts.change_locale(user, :ru, actor: user)

    with_config(:lagrange_kernel, product: EnglishOnly)
    :persistent_term.erase({Locale, :orphaned, "ru"})

    log =
      capture_log(fn ->
        assert Ash.get!(Accounts.User, user.id, actor: user).locale == :en
        assert Ash.get!(Accounts.User, user.id, actor: user).locale == :en
      end)

    assert length(String.split(log, ~s(stored language "ru"))) == 2

    assert %{rows: [["ru"]]} =
             Repo.query!("SELECT locale FROM users WHERE id = $1", [Ecto.UUID.dump!(user.id)])
  end
end
