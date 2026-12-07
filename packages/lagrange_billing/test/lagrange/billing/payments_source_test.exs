defmodule Lagrange.Billing.PaymentsSourceTest do
  @moduledoc "The offered providers read provider and currency from the running product (`billing/FR-030`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Billing.Payments

  defmodule Rubles do
    @moduledoc false
    @behaviour PaymentProviders.Provider

    @impl true
    def id, do: "rubles"
    @impl true
    def name, do: "Rubles"
    @impl true
    def configured?, do: true
    @impl true
    def mode, do: :test
    @impl true
    def currencies, do: ["RUB"]
    @impl true
    def start(_order, _return_url, _key), do: {:error, :unused}
    @impl true
    def notification(_raw_body, _headers, _opts), do: {:error, :unused}
    @impl true
    def refused_status, do: 400
    @impl true
    def payment(_ref), do: {:error, :unused}
    @impl true
    def refund(_ref, _money, _key), do: {:error, :unused}
    @impl true
    def refund_status(_refund_ref), do: {:error, :unused}
    @impl true
    def secrets, do: []
    @impl true
    def hosts, do: []
  end

  defmodule RubleRelease do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Rubles")
      currency(:rub)
    end

    billing do
      payments(Rubles)
    end
  end

  @tag scenario: "billing/FR-030/S3"
  @tag subject: "billing/FR-030/S3/one-product-one-answer"
  test "a product's currency and declared provider come from that product" do
    with_config(:lagrange_kernel, %{product: RubleRelease})

    assert Payments.offered() == [Rubles]
    assert Payments.provider() == Rubles
  end

  @tag scenario: "billing/FR-030/S3"
  @tag subject: "billing/FR-030/S3/release-currency-unchanged"
  test "a release reads the currency its declaration holds" do
    assert Lagrange.Billing.currency() ==
             Lagrange.Billing.currency(
               Lagrange.Product.Info.identity(Lagrange.Platform.Test.FixtureProduct)
             )

    assert Payments.offered() == PaymentProviders.Provider.offered(Lagrange.Billing.currency())
  end
end
