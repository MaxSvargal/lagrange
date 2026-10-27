defmodule Lagrange.Billing.RatesTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  # guards: billing/FR-020

  alias Lagrange.Billing.Rates

  @tag subject: "Lagrange.Billing.Rates.convert/4/whole-major-units"
  property "a converted amount is the list amount times the rate, in whole major units" do
    check all(
            cents <- integer(0..10_000_000),
            hundredths <- integer(1..1_000_000)
          ) do
      rate = Decimal.new(hundredths) |> Decimal.div(100)
      rates = %{{"USD", "AMD"} => rate}

      expected =
        cents
        |> Decimal.new()
        |> Decimal.mult(rate)
        |> Decimal.div(100)
        |> Decimal.round(0, :half_up)
        |> Decimal.to_integer()
        |> Kernel.*(100)

      assert {:ok, ^expected, ^rate} = Rates.convert(cents, "USD", "AMD", rates)
      assert rem(expected, 100) == 0
    end
  end

  @tag subject: "Lagrange.Billing.Rates.convert/4/no-rate"
  property "a pair with no rate does not convert" do
    check all(cents <- integer(0..10_000_000), to <- member_of(~w(AMD EUR RUB))) do
      assert Rates.convert(cents, "USD", to, %{}) == :no_rate
    end
  end

  @tag subject: "Lagrange.Billing.Rates.convert/4/same-currency"
  test "the same currency converts at 1, cents kept" do
    assert {:ok, 1999, rate} = Rates.convert(1999, "USD", "usd", %{})
    assert Decimal.eq?(rate, 1)
  end

  @tag subject: "Lagrange.Billing.Rates.convert/4/minor-units"
  test "a currency charged in cents keeps them" do
    assert {:ok, 1840, _rate} =
             Rates.convert(2000, "USD", "EUR", %{{"USD", "EUR"} => Decimal.new("0.92")})
  end

  @tag subject: "Lagrange.Billing.Rates.parse/1/operator-spec"
  test "the operator's spec parses, skipping a malformed pair" do
    rates = Rates.parse("USD:AMD=365, usd:eur=0.92,USD:RUB=abc,bad")
    assert Map.keys(rates) |> Enum.sort() == [{"USD", "AMD"}, {"USD", "EUR"}]
    assert Decimal.eq?(rates[{"USD", "AMD"}], 365)
    assert {:ok, 730_000, _rate} = Rates.convert(2000, "USD", "AMD", rates)
  end
end
