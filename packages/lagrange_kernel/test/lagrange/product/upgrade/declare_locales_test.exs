defmodule Lagrange.Product.Upgrade.DeclareLocalesTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  alias Lagrange.Product.Upgrade

  @product """
  defmodule Test.Product do
    use Lagrange.Product

    identity do
      name("Test")
      currency(:usd)
    end
  end
  """

  @tag subject: "Lagrange.Product.Upgrade.declare_locales/1/declares-once"
  test "a product with Russian catalogues declares Russian, once" do
    igniter =
      test_project(files: %{"lib/test/product.ex" => @product})
      |> Upgrade.declare_locales(["en", "ru"])

    assert content(igniter, "lib/test/product.ex") =~
             ~r/locales do\n\s+locale\(:ru, name: "\x{0420}\x{0443}\x{0441}\x{0441}\x{043A}\x{0438}\x{0439}", english: "Russian"\)\n\s+end/u

    igniter
    |> apply_igniter!()
    |> Upgrade.declare_locales(["en", "ru"])
    |> assert_unchanged()
  end

  @tag subject: "Lagrange.Product.Upgrade.declare_locales/1/unnamed-language-notice"
  test "a language the platform cannot name is left to a notice" do
    igniter =
      test_project(files: %{"lib/test/product.ex" => @product})
      |> Upgrade.declare_locales(["pt"])

    refute content(igniter, "lib/test/product.ex") =~ "locales do"
    assert Enum.any?(igniter.notices, &(&1 =~ "catalogues for pt"))
  end

  @tag subject: "Lagrange.Product.Upgrade.declare_locales/1/english-only-unchanged"
  test "an English-only product is unchanged" do
    test_project(files: %{"lib/test/product.ex" => @product})
    |> Upgrade.declare_locales(["en"])
    |> assert_unchanged()
  end

  defp content(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)
end
