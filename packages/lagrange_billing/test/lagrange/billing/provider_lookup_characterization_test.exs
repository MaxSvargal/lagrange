defmodule Lagrange.Billing.ProviderLookupCharacterizationTest.Stub do
  @moduledoc "A provider in dollars that tells the test process which one started a payment."

  defmacro __using__(opts) do
    quote do
      @behaviour LagrangePayments.Provider

      @impl true
      def id, do: unquote(opts[:id])
      @impl true
      def name, do: unquote(opts[:name])
      @impl true
      def configured?, do: true
      @impl true
      def mode, do: :test
      @impl true
      def currencies, do: ["USD"]

      @impl true
      def start(_order, _return_url, key) do
        owner = List.last([self() | Process.get(:"$callers", [])])
        send(owner, {:started, id()})
        {:ok, %{ref: id() <> "-" <> key, redirect: "https://pay.test/" <> id() <> "-" <> key}}
      end

      @impl true
      def notification(raw_body, _headers, _ip), do: {:ok, raw_body}
      @impl true
      def refused_status, do: 400
      @impl true
      def payment(_ref), do: {:error, :not_found}
      @impl true
      def refund(_ref, _money, key), do: {:ok, "refund-" <> key}
      @impl true
      def refund_status(_refund_ref), do: {:ok, :succeeded}
      @impl true
      def secrets, do: []
      @impl true
      def hosts, do: []
    end
  end
end

defmodule Lagrange.Billing.ProviderLookupCharacterizationTest.Home do
  @moduledoc "The release's default provider: first offered."
  use Lagrange.Billing.ProviderLookupCharacterizationTest.Stub, id: "home", name: "Home"
end

defmodule Lagrange.Billing.ProviderLookupCharacterizationTest.Other do
  @moduledoc "An offered provider that is not the default."
  use Lagrange.Billing.ProviderLookupCharacterizationTest.Stub, id: "other", name: "Other"
end

defmodule Lagrange.Billing.ProviderLookupCharacterizationTest do
  @moduledoc """
  What each billing path answers for a provider id that is offered but not
  the default (`other`), listed by `LagrangePayments.Provider` but not
  configured (`yookassa`), unknown (`nowhere`) and nil, before the lookups
  move behind `Lagrange.Billing.Payments.resolve/2`.
  """
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "sets the offered providers in the application env"

  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Billing
  alias Lagrange.Billing.{Payments, SubscriptionCharge, Subscriptions}
  alias Lagrange.Billing.ProviderLookupCharacterizationTest.{Home, Other}
  alias Lagrange.Platform.TestSupport.Generators

  @return "https://studio.test/settings/billing"

  setup do
    with_config(:lagrange_billing, [
      {Payments, providers: [Home, Other]},
      {Lagrange.Billing, rates: "USD:RUB=90"}
    ])

    Billing.seed_credit_pack!(
      %{key: "small", credits: 100, prices: %{"USD" => 500}, validity_months: 12},
      authorize?: false
    )

    plan =
      Billing.seed_plan!(
        %{key: "pro", tier: :pro, prices: %{"USD" => 2000}, included_tokens: 1_000},
        authorize?: false
      )

    %{plan: plan}
  end

  defp tenant, do: Generators.Tenancy.active_tenant()

  defp started do
    receive do
      {:started, id} -> id
    after
      0 -> nil
    end
  end

  defp subscription!(tenant, plan, provider, attrs \\ %{}) do
    now = DateTime.utc_now()

    Ash.Seed.seed!(
      Lagrange.Billing.Subscription,
      Map.merge(
        %{
          tenant_id: tenant.id,
          plan_id: plan.id,
          provider: provider,
          status: :active,
          currency: "USD",
          current_period_start: DateTime.add(now, -10, :day),
          current_period_end: DateTime.add(now, 20, :day)
        },
        attrs
      )
    )
  end

  defp purchase!(tenant, provider) do
    Ash.Seed.seed!(Lagrange.Billing.CreditPurchase, %{
      tenant_id: tenant.id,
      pack_key: "small",
      credits: 100,
      validity_months: 12,
      total_cents: 500,
      currency: "USD",
      state: :paid,
      provider: provider,
      provider_ref: "ref-" <> Ash.UUID.generate(),
      paid_at: DateTime.utc_now()
    })
  end

  @tag subject: "Lagrange.Billing/default-is-the-first-offered-provider"
  test "the default is the first offered provider" do
    assert Payments.provider() == Home
    assert Payments.offered() == [Home, Other]
  end

  describe "Billing.checkout/4 with provider:" do
    @tag subject: "Lagrange.Billing/checkout-offered-id-starts-there"
    test "an offered id that is not the default starts there", %{plan: plan} do
      assert {:ok, "https://pay.test/other-" <> _key} =
               Billing.checkout(tenant(), plan, @return, provider: "other")

      assert started() == "other"
    end

    @tag subject: "Lagrange.Billing/checkout-unconfigured-id-is-refused"
    test "a listed but unconfigured id is refused", %{plan: plan} do
      assert Billing.checkout(tenant(), plan, @return, provider: "yookassa") ==
               {:error, :payments_disabled}

      assert started() == nil
    end

    @tag subject: "Lagrange.Billing/checkout-unknown-id-is-refused"
    test "an unknown id is refused", %{plan: plan} do
      assert Billing.checkout(tenant(), plan, @return, provider: "nowhere") ==
               {:error, :payments_disabled}

      assert started() == nil
    end

    @tag subject: "Lagrange.Billing/checkout-nil-starts-at-the-default"
    test "nil starts at the default", %{plan: plan} do
      assert {:ok, "https://pay.test/home-" <> _key} =
               Billing.checkout(tenant(), plan, @return, provider: nil)

      assert started() == "home"
    end
  end

  describe "Billing.buy_credit_pack/4 with provider:" do
    @tag subject: "Lagrange.Billing/credit-pack-offered-id-buys-there"
    test "an offered id that is not the default buys there" do
      assert {:ok, %{redirect: "https://pay.test/other-" <> _key}} =
               Billing.buy_credit_pack(tenant().id, "small", @return, provider: "other")

      assert started() == "other"
    end

    @tag subject: "Lagrange.Billing/credit-pack-unconfigured-id-buys-at-the-default"
    test "a listed but unconfigured id buys at the default" do
      assert {:ok, %{redirect: "https://pay.test/home-" <> _key}} =
               Billing.buy_credit_pack(tenant().id, "small", @return, provider: "yookassa")

      assert started() == "home"
    end

    @tag subject: "Lagrange.Billing/credit-pack-unknown-id-buys-at-the-default"
    test "an unknown id buys at the default" do
      assert {:ok, %{redirect: "https://pay.test/home-" <> _key}} =
               Billing.buy_credit_pack(tenant().id, "small", @return, provider: "nowhere")

      assert started() == "home"
    end

    @tag subject: "Lagrange.Billing/credit-pack-nil-buys-at-the-default"
    test "nil buys at the default" do
      assert {:ok, %{redirect: "https://pay.test/home-" <> _key}} =
               Billing.buy_credit_pack(tenant().id, "small", @return, provider: nil)

      assert started() == "home"
    end
  end

  describe "Subscriptions.upgrade_amount/3" do
    @tag subject: "Lagrange.Billing.Subscriptions/upgrade-at-unconfigured-provider-prorates"
    test "a subscription at the listed but unconfigured provider prorates in its own currency",
         %{plan: plan} do
      business =
        Billing.seed_plan!(
          %{key: "business", tier: :business, prices: %{"USD" => 5000}, included_tokens: 10_000},
          authorize?: false
        )

      now = DateTime.utc_now()
      at_listed = tenant() |> subscription!(plan, "yookassa") |> Ash.load!(:plan)
      at_home = %{at_listed | provider: "home"}

      amount = Subscriptions.upgrade_amount(at_listed, business, now)

      assert is_integer(amount) and amount > 0 and amount < 3000
      assert amount == Subscriptions.upgrade_amount(at_home, business, now)
    end
  end

  describe "Subscriptions.renew/2" do
    @tag subject: "Lagrange.Billing.Subscriptions/renewal-at-unconfigured-provider-is-declined"
    test "a due renewal saved at the listed but unconfigured provider is priced there and declined",
         %{plan: plan} do
      tenant = tenant()
      now = DateTime.utc_now()

      subscription =
        subscription!(tenant, plan, "yookassa", %{
          method_ref: "pm-saved",
          current_period_start: DateTime.add(now, -31, :day),
          current_period_end: DateTime.add(now, -1, :day)
        })

      Subscriptions.renew(subscription, now)

      assert [charge] =
               SubscriptionCharge
               |> Ash.Query.filter(subscription_id == ^subscription.id and kind == :renewal)
               |> Ash.Query.set_tenant(tenant.id)
               |> Ash.read!(authorize?: false)

      assert charge.currency == "RUB"
      assert charge.list_currency == "USD"
      assert charge.list_amount == 2000
      assert charge.state == :declined
      assert charge.reason == "the saved payment method is at yookassa, which is not set up"
    end
  end

  describe "the provider name Billing.payments/1 shows" do
    @tag subject: "Lagrange.Billing/payments-shows-the-provider-name"
    test "an offered id shows the provider's name, any other id itself, nil nothing" do
      for {id, shown} <- [
            {"other", "Other"},
            {"yookassa", "yookassa"},
            {"nowhere", "nowhere"},
            {nil, nil}
          ] do
        tenant = tenant()
        purchase!(tenant, id)
        assert [%{provider: ^shown}] = Billing.payments(tenant.id)
      end
    end
  end
end
