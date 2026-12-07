defmodule Lagrange.Billing.CheckoutTest.Stub do
  @moduledoc """
  A provider the test drives: it starts one session per idempotency key,
  tells the test process what it was asked and whether a transaction was
  open, and reports each payment as the test set it (pending by default).
  """

  defmacro __using__(opts) do
    quote do
      @behaviour PaymentProviders.Provider

      @impl true
      def id, do: unquote(opts[:id])
      @impl true
      def name, do: unquote(opts[:name])
      @impl true
      def configured?, do: true
      @impl true
      def mode, do: :test
      @impl true
      def currencies, do: unquote(opts[:currencies])
      @impl true
      def start(order, _return_url, key),
        do: Lagrange.Billing.CheckoutTest.Stub.start(id(), order, key)

      @impl true
      def notification(raw_body, _headers, _ip), do: {:ok, raw_body}
      @impl true
      def refused_status, do: 400
      @impl true
      def payment(ref), do: Lagrange.Billing.CheckoutTest.Stub.payment(ref)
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

  @doc "Opens (or returns) the session for `key` and reports the call to the test process."
  def start(id, order, key) do
    ref = id <> "-" <> key
    send(owner(), {:started, id, key, order, repo().in_transaction?()})
    Process.put({__MODULE__, :order, ref}, order)
    {:ok, %{ref: ref, redirect: "https://pay.test/" <> ref}}
  end

  @doc "The payment `ref` as the test set it with `set/2`."
  def payment(ref) do
    order = lookup({__MODULE__, :order, ref})
    status = lookup({__MODULE__, :status, ref}) || :pending

    {:ok,
     %{
       status: status,
       amount: order && order.total_cents,
       currency: order && order.currency,
       order_id: order && to_string(order.id),
       reason: lookup({__MODULE__, :reason, ref})
     }}
  end

  @doc "Sets the status, and the decline reason, the provider reports for `ref`."
  def set(ref, status, reason \\ nil) do
    Process.put({__MODULE__, :reason, ref}, reason)
    Process.put({__MODULE__, :status, ref}, status)
  end

  defp lookup(key) do
    {:dictionary, dictionary} = Process.info(owner(), :dictionary)

    case List.keyfind(dictionary, key, 0) do
      {^key, value} -> value
      nil -> nil
    end
  end

  defp repo, do: AshPostgres.DataLayer.Info.repo(Lagrange.Billing.SubscriptionCharge)

  defp owner, do: List.last([self() | Process.get(:"$callers", [])])
end

defmodule Lagrange.Billing.CheckoutTest.Dollars do
  @moduledoc "A provider that takes dollars and keeps no cards."
  use Lagrange.Billing.CheckoutTest.Stub, id: "dollars", name: "Dollars", currencies: ["USD"]
end

defmodule Lagrange.Billing.CheckoutTest.Drams do
  @moduledoc "A provider that takes only dram and keeps no cards."
  use Lagrange.Billing.CheckoutTest.Stub, id: "drams", name: "Drams", currencies: ["AMD"]
end

defmodule Lagrange.Billing.CheckoutTest.Rubles do
  @moduledoc "A provider that takes only roubles and keeps no cards."
  use Lagrange.Billing.CheckoutTest.Stub, id: "rubles", name: "Rubles", currencies: ["RUB"]
end

defmodule Lagrange.Billing.CheckoutTest.DramRelease do
  @moduledoc "A release listed in dollars that declares the dram provider."
  use Lagrange.Product

  identity do
    name("Dram release")
    currency(:usd)
  end

  billing do
    payments(Lagrange.Billing.CheckoutTest.Drams)
  end
end

defmodule Lagrange.Billing.CheckoutTest.RubleRelease do
  @moduledoc "A release listed in roubles."
  use Lagrange.Product

  identity do
    name("Ruble release")
    currency(:rub)
  end
end

defmodule Lagrange.Billing.CheckoutTest do
  @moduledoc """
  A tenant's checkout through a provider behind the interface: one live
  subscription and one open checkout (`billing/FR-016`), the provider asked
  with no transaction open (`billing/FR-027`), the return before and without
  the notification (`billing/FR-005`), the price per currency
  (`billing/FR-020`) and the chosen provider (`billing/FR-030`).
  """
  # Sync: node_global, app_env -- a release switch reloads the product declaration's persistent term.
  use Lagrange.Platform.DataCase, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Billing.CheckoutTest.{Dollars, DramRelease, Drams, Rubles, RubleRelease, Stub}
  alias Lagrange.Billing.{Payments, Subscription, SubscriptionCharge, Subscriptions}
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Product.Declaration

  @return "https://studio.test/settings/billing"

  setup do
    on_exit(fn -> Declaration.load!() end)
    %{tenant: Generators.Tenancy.active_tenant()}
  end

  defp providers(list, extra \\ []),
    do: with_config(:lagrange_billing, [{Payments, providers: list} | extra])

  defp release(product) do
    with_config(:lagrange_kernel, %{product: product})
    Declaration.load!()
  end

  defp plan!(prices),
    do:
      Lagrange.Billing.seed_plan!(
        %{key: "pro", tier: :pro, prices: prices, included_tokens: 1_000},
        authorize?: false
      )

  defp subscribe!(tenant, plan) do
    now = DateTime.utc_now()

    Ash.Seed.seed!(Lagrange.Billing.Subscription, %{
      tenant_id: tenant.id,
      plan_id: plan.id,
      provider: "contract",
      status: :active,
      currency: "USD",
      current_period_start: DateTime.add(now, -1, :day),
      current_period_end: DateTime.add(now, 29, :day)
    })

    tenant = Ash.get!(Lagrange.Tenancy.Tenant, tenant.id, authorize?: false)
    Lagrange.Tenancy.derive_tenant_plan!(tenant, authorize?: false)
  end

  defp charges(tenant, filter \\ []) do
    SubscriptionCharge
    |> Ash.Query.do_filter(filter)
    |> Ash.Query.set_tenant(tenant.id)
    |> Ash.read!(authorize?: false)
  end

  defp subscription(tenant) do
    Subscription
    |> Ash.Query.set_tenant(tenant.id)
    |> Ash.read_one!(authorize?: false)
  end

  defp started do
    receive do
      {:started, id, key, order, in_transaction?} ->
        %{id: id, key: key, order: order, in_transaction?: in_transaction?}
    after
      0 -> nil
    end
  end

  defp notify(source, ref) do
    Plug.Test.conn(:post, "/payments/#{source}", ref)
    |> Map.put(:path_params, %{"source" => source})
    |> Plug.Conn.assign(:raw_body, ref)
    |> Subscriptions.notification()
  end

  describe "one live subscription and one open checkout" do
    setup do: providers([Dollars])

    @tag scenario: "billing/FR-016/S1"
    test "a subscribed organization is refused and nothing starts at the provider", %{
      tenant: tenant
    } do
      subscribe!(tenant, plan!(%{"USD" => 2000}))

      assert Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return) ==
               {:error, :already_subscribed}

      assert started() == nil
      assert charges(tenant) == []
    end

    @tag scenario: "billing/FR-016/S2"
    test "a second press for the same plan is sent to the same checkout", %{tenant: tenant} do
      plan = plan!(%{"USD" => 2000})

      assert {:ok, first} = Subscriptions.checkout(tenant, plan, @return)
      assert {:ok, ^first} = Subscriptions.checkout(tenant, plan, @return)

      assert %{key: key} = started()
      assert %{key: ^key} = started()
      assert [_one] = charges(tenant)
    end

    @tag scenario: "billing/FR-016/S4"
    test "two presses at once leave one open checkout and send both to it", %{tenant: tenant} do
      plan = plan!(%{"USD" => 2000})

      redirects =
        1..2
        |> Enum.map(fn _press ->
          Task.async(fn -> Subscriptions.checkout(tenant, plan, @return) end)
        end)
        |> Task.await_many()

      assert [{:ok, redirect}, {:ok, redirect}] = redirects
      assert [%{state: :pending}] = charges(tenant)
      assert [%{key: key}, %{key: key}] = [started(), started()]
    end
  end

  describe "the provider is asked with no transaction open" do
    setup do: providers([Dollars])

    @tag scenario: "billing/FR-027/S1"
    test "the start runs outside a transaction and the charge records its reference", %{
      tenant: tenant
    } do
      assert {:ok, "https://pay.test/" <> ref} =
               Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return)

      assert %{id: "dollars", in_transaction?: false} = started()
      assert [%{ref: ^ref, state: :pending, kind: :start}] = charges(tenant)
    end

    @tag scenario: "billing/FR-027/S2"
    test "a repeated checkout of one plan keeps one pending start charge", %{tenant: tenant} do
      plan = plan!(%{"USD" => 2000})

      assert {:ok, _redirect} = Subscriptions.checkout(tenant, plan, @return)
      assert {:ok, _redirect} = Subscriptions.checkout(tenant, plan, @return)

      assert [%{kind: :start, state: :pending}] = charges(tenant)
    end
  end

  describe "the tenant pays only at the provider" do
    setup do: providers([Dollars])

    @tag scenario: "billing/FR-005/S1"
    test "returning before the notification shows the upgrade pending", %{tenant: tenant} do
      assert {:ok, _redirect} = Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return)

      assert :ok = Subscriptions.confirm_checkouts(tenant.id)
      assert Subscriptions.pending?(tenant.id)
      assert subscription(tenant) == nil
    end

    @tag scenario: "billing/FR-005/S2"
    test "leaving checkout unpaid shows the free plan, with nothing pending", %{tenant: tenant} do
      assert {:ok, "https://pay.test/" <> ref} =
               Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return)

      Stub.set(ref, :canceled)
      assert :ok = Subscriptions.confirm_checkouts(tenant.id)

      refute Subscriptions.pending?(tenant.id)
      assert [%{state: :abandoned}] = charges(tenant)
      assert Ash.get!(Lagrange.Tenancy.Tenant, tenant.id, authorize?: false).plan == :free
      assert :ok = Subscriptions.confirm_checkouts(tenant.id)
      refute Subscriptions.pending?(tenant.id)
    end

    @tag subject: "Lagrange.Billing.Subscriptions/declined-payment-keeps-its-reason"
    test "a payment the provider declined keeps its reason and answers it", %{tenant: tenant} do
      assert {:ok, "https://pay.test/" <> ref} =
               Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return)

      Stub.set(ref, :canceled, "Card declined")

      assert {:declined, "Card declined"} = Subscriptions.confirm_checkouts(tenant.id)
      assert [%{state: :abandoned, reason: "Card declined"}] = charges(tenant)
      assert :ok = Subscriptions.confirm_checkouts(tenant.id)
    end

    @tag subject: "Lagrange.Billing.Subscriptions/unpaid-upgrade-retries-fresh"
    test "a prepaid upgrade left unpaid opens a fresh checkout on the next try", %{tenant: tenant} do
      assert {:ok, "https://pay.test/" <> ref} =
               Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return)

      Stub.set(ref, :succeeded)
      assert :ok = Subscriptions.confirm_checkouts(tenant.id)

      bigger =
        Lagrange.Billing.seed_plan!(
          %{key: "max", tier: :pro, prices: %{"USD" => 9000}, included_tokens: 5_000},
          authorize?: false
        )

      assert {:error, {:requires_action, "https://pay.test/" <> first}} =
               Subscriptions.change_plan(subscription(tenant), bigger, DateTime.utc_now(),
                 return_url: @return
               )

      Stub.set(first, :canceled, "Card declined")
      assert {:declined, "Card declined"} = Subscriptions.confirm_checkouts(tenant.id)

      assert {:error, {:requires_action, "https://pay.test/" <> second}} =
               Subscriptions.change_plan(subscription(tenant), bigger, DateTime.utc_now(),
                 return_url: @return
               )

      refute second == first

      assert [%{state: :pending}] =
               Enum.filter(charges(tenant), &(&1.kind == :plan_change and &1.ref == second))
    end

    @tag scenario: "billing/FR-005/S3"
    test "a provider that keeps no cards leaves an active subscription with no method", %{
      tenant: tenant
    } do
      assert {:ok, "https://pay.test/" <> ref} =
               Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return)

      Stub.set(ref, :succeeded)
      assert :ok = Subscriptions.confirm_checkouts(tenant.id)

      assert %{status: :active, method_ref: nil, provider: "dollars"} =
               subscription = subscription(tenant)

      assert Subscriptions.prepaid?(subscription)
      refute Enum.any?(charges(tenant), &Map.get(&1, :method_ref))
    end
  end

  @tag scenario: "billing/FR-002/S1"
  test "a notification delivered twice applies once", %{tenant: tenant} do
    providers([Dollars])

    assert {:ok, "https://pay.test/" <> ref} =
             Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return)

    Stub.set(ref, :succeeded)
    assert {200, _outcome} = notify("dollars", ref)
    first = subscription(tenant)
    assert {200, _outcome} = notify("dollars", ref)

    assert subscription(tenant) == first
    assert [%{state: :paid}] = charges(tenant)
  end

  describe "a price per currency" do
    @tag scenario: "billing/FR-020/S1"
    test "each release offers the plan at its own price through its own provider", %{
      tenant: tenant
    } do
      plan = plan!(%{"USD" => 2000, "RUB" => 190_000})
      providers([Dollars, Rubles])

      assert {:ok, _redirect} = Subscriptions.checkout(tenant, plan, @return)
      assert %{id: "dollars", order: %{total_cents: 2000, currency: "USD"}} = started()
      assert Lagrange.Billing.format_offer(2000, "USD", Dollars) == "$20"

      other = Generators.Tenancy.active_tenant()
      release(RubleRelease)
      providers([Rubles, Dollars])

      assert {:ok, _redirect} = Subscriptions.checkout(other, plan, @return)
      assert %{id: "rubles", order: %{total_cents: 190_000, currency: "RUB"}} = started()
      refute Lagrange.Billing.format_offer(190_000, "RUB", Rubles) =~ "$"
    end

    @tag scenario: "billing/FR-020/S2"
    test "a dollar price is charged in dram at the operator's rate", %{tenant: tenant} do
      providers([Drams], [{Lagrange.Billing, rates: "USD:AMD=365"}])

      assert {:ok, _redirect} = Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return)

      assert %{order: %{total_cents: 730_000, currency: "AMD"}} = started()

      assert [
               %{amount: 730_000, currency: "AMD", list_amount: 2000, list_currency: "USD"} =
                 charge
             ] =
               charges(tenant)

      assert Decimal.equal?(charge.rate, 365)
      assert Lagrange.Billing.format_charge(charge) == "$20 · 7 300 ֏"
    end

    @tag scenario: "billing/FR-020/S3"
    test "with no rate the dram provider is not offered and no checkout starts", %{
      tenant: tenant
    } do
      release(DramRelease)

      refute Drams in Payments.offered()
      refute Payments.sells?(Drams, "USD")

      assert Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return, provider: "drams") ==
               {:error, :payments_disabled}

      assert started() == nil
    end
  end

  describe "a listed currency the product chooses" do
    setup do: providers([Dollars, Rubles], [{Lagrange.Billing, rates: "USD:RUB=95"}])

    @tag scenario: "billing/FR-2223/S1"
    test "the checkout charges the plan's listed amount and the subscription keeps it", %{
      tenant: tenant
    } do
      plan = plan!(%{"USD" => 2000, "RUB" => 189_000})

      assert {:ok, "https://pay.test/" <> ref} =
               Subscriptions.checkout(tenant, plan, @return, currency: :rub, provider: "rubles")

      assert %{id: "rubles", order: %{total_cents: 189_000, currency: "RUB"}} = started()
      assert [%{amount: 189_000, currency: "RUB", list_currency: nil}] = charges(tenant)

      Stub.set(ref, :succeeded)
      assert :ok = Subscriptions.confirm_checkouts(tenant.id)
      assert %{currency: "RUB", provider: "rubles"} = subscription = subscription(tenant)

      assert {:ok, _renewed} =
               Subscriptions.renew(subscription, DateTime.add(subscription.current_period_end, 1))

      assert [%{amount: 189_000, currency: "RUB"}] = charges(tenant, kind: :renewal)
    end

    @tag subject: "Lagrange.Billing.Subscriptions/unpriced-listed-currency"
    test "a currency the plan does not list opens no checkout", %{tenant: tenant} do
      plan = plan!(%{"USD" => 2000, "RUB" => 189_000})

      assert Subscriptions.checkout(tenant, plan, @return, currency: "EUR", provider: "rubles") ==
               {:error, :unpriced}

      assert started() == nil
      assert charges(tenant) == []
    end

    @tag subject: "Lagrange.Billing.Subscriptions/retry-in-another-listed-currency"
    test "a retry in another listed currency never reuses the other currency's session", %{
      tenant: tenant
    } do
      plan = plan!(%{"USD" => 2000, "RUB" => 190_000})

      assert {:ok, dollars} = Subscriptions.checkout(tenant, plan, @return, provider: "rubles")
      assert %{order: %{total_cents: 190_000, currency: "RUB"}} = started()

      assert {:ok, rubles} =
               Subscriptions.checkout(tenant, plan, @return, currency: "RUB", provider: "rubles")

      refute rubles == dollars
      assert %{order: %{total_cents: 190_000, currency: "RUB"}} = started()

      assert [%{list_currency: nil}] = charges(tenant, state: :pending)
      assert [%{list_currency: "USD"}] = charges(tenant, state: :abandoned)
    end

    @tag scenario: "billing/FR-2223/S2"
    test "a caller without a currency keeps the release currency and its conversion", %{
      tenant: tenant
    } do
      plan = plan!(%{"USD" => 2000, "RUB" => 189_000})

      assert {:ok, _redirect} = Subscriptions.checkout(tenant, plan, @return)
      assert %{id: "dollars", order: %{total_cents: 2000, currency: "USD"}} = started()

      other = Generators.Tenancy.active_tenant()
      assert {:ok, _redirect} = Subscriptions.checkout(other, plan, @return, provider: "rubles")
      assert %{id: "rubles", order: %{total_cents: 190_000, currency: "RUB"}} = started()

      assert [%{amount: 190_000, currency: "RUB", list_amount: 2000, list_currency: "USD"}] =
               charges(other)
    end
  end

  describe "the tenant chooses the provider" do
    @tag scenario: "billing/FR-030/S1"
    test "the chosen provider takes the payment and keeps the subscription", %{tenant: tenant} do
      providers([Dollars, Drams], [{Lagrange.Billing, rates: "USD:AMD=365"}])

      assert {:ok, "https://pay.test/" <> ref} =
               Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return, provider: "drams")

      assert %{id: "drams"} = started()
      Stub.set(ref, :succeeded)
      assert :ok = Subscriptions.confirm_checkouts(tenant.id)
      assert %{provider: "drams"} = subscription(tenant)
    end

    @tag scenario: "billing/FR-030/S2"
    test "a provider without configuration is not offered", %{tenant: _tenant} do
      release(DramRelease)
      with_config(:lagrange_billing, [{Lagrange.Billing, rates: "USD:AMD=365"}])

      assert Payments.offered() == [Drams]
      assert Payments.provider() == Drams
    end
  end

  @tag scenario: "billing/FR-007/S1"
  test "with no provider configured billing is off and no checkout starts", %{tenant: tenant} do
    providers([])

    refute Lagrange.Billing.enabled?()

    assert Subscriptions.checkout(tenant, plan!(%{"USD" => 2000}), @return) ==
             {:error, :payments_disabled}

    assert started() == nil
  end
end
