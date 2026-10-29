defmodule Lagrange.Billing.MovedConfigTest do
  @moduledoc "Billing's keys under `:lagrange_billing`, and under `:lagrange_platform` for one pin with a warning."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2, without_config: 2]

  alias Lagrange.Billing.Rates

  setup do
    without_config(:lagrange_billing, [Lagrange.Billing, Rates])
    without_config(:lagrange_platform, [Lagrange.Billing, Rates])
    :ok
  end

  defp moved_warnings do
    for {name, check} <- Lagrange.Billing.Extension.boot_checks(),
        String.starts_with?(Atom.to_string(name), "moved_"),
        {:warn, message} <- [check.()],
        do: message
  end

  @tag subject: "Lagrange.Config.moved_env/3/reads-the-new-app"
  test "rates set under :lagrange_billing are read, with no warning" do
    with_config(:lagrange_billing, %{Lagrange.Billing => [rates: "USD:AMD=400"]})

    assert Rates.rate("USD", "AMD") == Decimal.new("400")
    assert moved_warnings() == []
  end

  @tag subject: "Lagrange.Config.moved_env/3/falls-back-to-the-old-app"
  test "rates set under :lagrange_platform are read, with one warning naming the new key" do
    with_config(:lagrange_platform, %{Lagrange.Billing => [rates: "USD:AMD=390"]})

    assert Rates.rate("USD", "AMD") == Decimal.new("390")
    assert [warning] = moved_warnings()
    assert warning =~ "move it to `config :lagrange_billing, Lagrange.Billing`"
  end

  @tag subject: "Lagrange.Config.moved_env/3/the-new-app-wins"
  test "with the key under both apps, :lagrange_billing's rates win" do
    with_config(:lagrange_billing, %{Lagrange.Billing => [rates: "USD:AMD=400"]})
    with_config(:lagrange_platform, %{Lagrange.Billing => [rates: "USD:AMD=390"]})

    assert Rates.rate("USD", "AMD") == Decimal.new("400")
    assert [_warning] = moved_warnings()
  end
end
