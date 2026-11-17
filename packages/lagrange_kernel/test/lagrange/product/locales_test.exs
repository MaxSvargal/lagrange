defmodule Lagrange.Product.LocalesTest do
  use ExUnit.Case, async: true

  alias Lagrange.Product.Info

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

  defp compile_error(name, locales) do
    error =
      assert_raise Spark.Error.DslError, fn ->
        Code.compile_string(
          """
          defmodule Lagrange.Product.LocalesTest.#{name} do
            use Lagrange.Product

            identity do
              name("#{name}")
              currency(:usd)
            end

            locales do
          #{Enum.map_join(locales, "\n", &"    locale(:#{&1}, name: \"x\", english: \"X\")")}
            end
          end
          """,
          "fixture_product.ex"
        )
      end

    Exception.message(error)
  end

  @tag subject: "Lagrange.Product.Info.locales/1/declaration-order"
  test "the declared languages read back in declaration order" do
    assert [
             %{code: :ru, name: "\u{0420}\u{0443}\u{0441}\u{0441}\u{043A}\u{0438}\u{0439}"},
             %{code: :zh, name: "中文", english: "Chinese"}
           ] =
             Info.locales(Declared)
  end

  @tag scenario: "platform/FR-035/S6"
  test "a language declared twice, or English declared, does not compile" do
    twice = compile_error("Twice", [:zh, :zh])
    assert twice =~ "language :zh is declared twice"
    assert twice =~ "fixture_product.ex"

    english = compile_error("English", [:en])
    assert english =~ "the language :en is the platform's own"
    assert english =~ "fixture_product.ex"
  end
end
