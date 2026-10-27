# guards: design/FR-334, amounts are minor units converted exactly at the edge
defmodule LagrangePayments.MoneyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangePayments.Money

  @currencies ~w(RUB USD EUR GBP JPY KRW CLP BHD KWD TND rub usd jpy)

  property "every integer round-trips through a decimal string in each currency" do
    check all(
            currency <- member_of(@currencies),
            amount <- one_of([integer(), integer(-1_000_000_000_000..1_000_000_000_000)])
          ) do
      assert Money.from_decimal_string(Money.to_decimal_string(amount, currency), currency) ==
               {:ok, amount}
    end
  end

  test "a currency's minor unit sets the decimal places" do
    assert Money.to_decimal_string(1050, "RUB") == "10.50"
    assert Money.to_decimal_string(5, "rub") == "0.05"
    assert Money.to_decimal_string(1050, "JPY") == "1050"
    assert Money.to_decimal_string(1050, "KWD") == "1.050"
  end

  test "a decimal string converts only when it is exact in the currency" do
    assert Money.from_decimal_string("10.50", "RUB") == {:ok, 1050}
    assert Money.from_decimal_string("10.5", "RUB") == {:ok, 1050}
    assert Money.from_decimal_string("10.500", "RUB") == {:ok, 1050}
    assert Money.from_decimal_string("10", "RUB") == {:ok, 1000}
    assert Money.from_decimal_string("10.505", "RUB") == :error
    assert Money.from_decimal_string("10.5", "JPY") == :error
    assert Money.from_decimal_string("ten", "RUB") == :error
    assert Money.from_decimal_string(nil, "RUB") == :error
    assert Money.from_decimal_string(10.5, "RUB") == :error
  end
end
