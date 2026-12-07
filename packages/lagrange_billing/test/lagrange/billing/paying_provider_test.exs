defmodule Lagrange.Billing.PayingProviderTest.Recorder do
  @moduledoc """
  A provider that tells the test process each payment read and refund it is
  asked for, and reports a payment it started as succeeded.
  """

  defmacro __using__(opts) do
    quote do
      @behaviour PaymentProviders.Provider

      @impl true
      def id, do: unquote(opts[:id])
      @impl true
      def name, do: unquote(opts[:id])
      @impl true
      def configured?, do: true
      @impl true
      def mode, do: :test
      @impl true
      def currencies, do: ["USD"]
      @impl true
      def start(order, _return_url, key),
        do: Lagrange.Billing.PayingProviderTest.Recorder.start(id(), order, key)

      @impl true
      def notification(raw_body, _headers, _ip), do: {:ok, raw_body}
      @impl true
      def refused_status, do: 400
      @impl true
      def payment(ref), do: Lagrange.Billing.PayingProviderTest.Recorder.payment(id(), ref)
      @impl true
      def refund(ref, money, key),
        do: Lagrange.Billing.PayingProviderTest.Recorder.refund(id(), ref, money, key)

      @impl true
      def refund_status(_refund_ref), do: {:ok, :succeeded}
      @impl true
      def secrets, do: []
      @impl true
      def hosts, do: []
    end
  end

  @doc "Opens a session named after the provider and the key, keeping its order."
  def start(id, order, key) do
    ref = id <> "-" <> key
    :persistent_term.put({__MODULE__, ref}, order)
    {:ok, %{ref: ref, redirect: "https://pay.test/" <> ref}}
  end

  @doc "A succeeded payment for an order this provider started; not found otherwise."
  def payment(id, ref) do
    send(owner(), {:payment, id, ref})

    case :persistent_term.get({__MODULE__, ref}, nil) do
      %{id: order_id} = order when binary_part(ref, 0, byte_size(id)) == id ->
        {:ok,
         %{
           status: :succeeded,
           amount: order.total_cents,
           currency: order.currency,
           order_id: to_string(order_id),
           reason: nil
         }}

      _other ->
        {:error, :not_found}
    end
  end

  @doc "Records the refund and answers its id."
  def refund(id, ref, money, key) do
    send(owner(), {:refund, id, ref, money})
    {:ok, "refund-" <> key}
  end

  defp owner, do: List.last([self() | Process.get(:"$callers", [])])
end

defmodule Lagrange.Billing.PayingProviderTest.First do
  @moduledoc "The release's default provider."
  use Lagrange.Billing.PayingProviderTest.Recorder, id: "first"
end

defmodule Lagrange.Billing.PayingProviderTest.Second do
  @moduledoc "A second offered provider."
  use Lagrange.Billing.PayingProviderTest.Recorder, id: "second"
end

defmodule Lagrange.Billing.PayingProviderTest do
  @moduledoc """
  A payment is confirmed and refunded at the provider that took it, not at
  the release's default (`billing/FR-025`, `billing/FR-030`).
  """
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "sets the offered providers in the application env"

  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Billing
  alias Lagrange.Billing.{CreditPacks, Payments, Subscriptions}
  alias Lagrange.Billing.Effects.RefundCreditPayment
  alias Lagrange.Billing.PayingProviderTest.{First, Second}
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Resource.Effects.Testing

  @return "https://studio.test/settings/billing"

  setup do
    with_config(:lagrange_billing, [{Payments, providers: [First, Second]}])

    Billing.seed_credit_pack!(
      %{key: "small", credits: 100, prices: %{"USD" => 500}, validity_months: 12},
      authorize?: false
    )

    %{tenant: Generators.Tenancy.active_tenant()}
  end

  defp bought(tenant) do
    {:ok, %{purchase: purchase}} =
      Billing.buy_credit_pack(tenant.id, "small", @return, provider: "second")

    purchase
  end

  @tag subject: "Lagrange.Billing.CreditPacks.confirm/1/confirms-at-the-paying-provider"
  test "a pack paid at the second provider is confirmed there and granted", %{tenant: tenant} do
    purchase = bought(tenant)

    assert {:ok, _outcome} = CreditPacks.confirm(purchase)

    assert_received {:payment, "second", _ref}
    refute_received {:payment, "first", _ref}
    assert [%{provider: "second", credits: 100}] = CreditPacks.grants(tenant.id)
  end

  @tag subject: "Lagrange.Billing.Effects.RefundCreditPayment/refunds-at-the-paying-provider"
  test "a refunded pack paid at the second provider is refunded there", %{tenant: tenant} do
    purchase = bought(tenant)
    {:ok, _outcome} = CreditPacks.confirm(purchase)
    [grant] = CreditPacks.grants(tenant.id)

    {:ok, _refunded} = Billing.refund_credit_grant(grant, "asked", authorize?: false)
    Testing.run_effects()

    ref = grant.payment_ref
    assert_received {:refund, "second", ^ref, %{amount: 500, currency: "USD"}}
    refute_received {:refund, "first", _ref, _money}
  end

  @tag scenario: "billing/FR-1953/S1"
  test "a grant read without its provider, as the admin screen reads it, is refunded there",
       %{tenant: tenant} do
    purchase = bought(tenant)
    {:ok, _outcome} = CreditPacks.confirm(purchase)
    [%{id: id, payment_ref: ref}] = CreditPacks.grants(tenant.id)

    grant =
      Lagrange.Billing.CreditGrant
      |> Ash.Query.filter(id == ^id)
      |> Ash.Query.select([:id, :tenant_id, :credits_left, :refunded_at])
      |> Ash.read_one!(authorize?: false)

    {:ok, refunded} = Billing.refund_credit_grant(grant, "asked", authorize?: false)
    Testing.run_effects()

    assert refunded.credits_left == 0
    assert_received {:refund, "second", ^ref, %{amount: 500, currency: "USD"}}
  end

  @tag subject:
         "Lagrange.Billing.Effects.RefundCreditPayment/refunds-an-old-payload-at-the-default"
  test "a refund queued without a provider is refunded at the default" do
    payload = %{"payment_ref" => "first-old", "amount" => 500, "currency" => "USD"}

    assert {:ok, "refund-k"} = RefundCreditPayment.run(payload, %{key: "k"})
    assert_received {:refund, "first", "first-old", %{amount: 500, currency: "USD"}}
  end

  @tag subject: "Lagrange.Billing.Subscriptions.credit/3/refunds-at-the-paying-provider"
  test "a subscription charged at the second provider is credited there", %{tenant: tenant} do
    plan =
      Billing.seed_plan!(
        %{key: "pro", tier: :pro, prices: %{"USD" => 2000}, included_tokens: 1_000},
        authorize?: false
      )

    now = DateTime.utc_now()

    subscription =
      Ash.Seed.seed!(Lagrange.Billing.Subscription, %{
        tenant_id: tenant.id,
        plan_id: plan.id,
        provider: "second",
        status: :active,
        currency: "USD",
        current_period_start: DateTime.add(now, -1, :day),
        current_period_end: DateTime.add(now, 29, :day)
      })

    Ash.Seed.seed!(Lagrange.Billing.SubscriptionCharge, %{
      tenant_id: tenant.id,
      subscription_id: subscription.id,
      kind: :start,
      plan_id: plan.id,
      key: "start-1",
      attempt: 1,
      amount: 2000,
      overage_credits: 0,
      overage_amount: 0,
      currency: "USD",
      provider: "second",
      ref: "second-paid",
      test: true,
      state: :paid,
      paid_at: now
    })

    assert {:ok, "refund-credit-c1"} = Subscriptions.credit(subscription, 700, "c1")
    assert_received {:refund, "second", "second-paid", %{amount: 700, currency: "USD"}}
    refute_received {:refund, "first", _ref, _money}
  end
end
