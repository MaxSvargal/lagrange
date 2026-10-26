defmodule Axonn.Billing.Subscriptions do
  @moduledoc """
  The subscription lifecycle the platform runs itself over
  `Axonn.Billing.Payments` (`billing/FR-003` to `FR-006`): the hosted
  checkout that starts a subscription, the renewal charge with its overage
  line, the past-due schedule, plan changes and cancellation. Every charge is
  a `SubscriptionCharge` recorded before the provider is asked, under the key
  `AxonnPayments.Renewal` derives, and the subscription moves only through
  its own actions once the charge is confirmed paid.
  """

  require Ash.Query
  require Logger

  alias Axonn.Billing
  alias Axonn.Billing.{CreditPacks, Payments, Plan, Subscription, SubscriptionCharge}
  alias Axonn.Billing.Workers
  alias AxonnPayments.{Proration, Renewal}

  @lock_namespace 0x4158_4E32
  @live [:active, :past_due, :trialing, :incomplete]
  @late_days 35

  @doc """
  Starts the provider's hosted checkout of `plan` for `tenant`, saving the
  payment method, and returns its redirect. Coming back lands on
  `return_url`. An organization with a live subscription is refused with
  `:already_subscribed`; a checkout left open for the same plan is reused.
  `opts`: `email` for the provider's receipt.

  The provider is asked with no transaction open (`billing/FR-027`): which
  pending starts it canceled is read first, the charge is chosen under the
  tenant's lock and committed, then the provider starts the checkout, keyed
  by the charge, so two checkouts sharing a charge share its session.
  """
  @spec checkout(map(), Plan.t(), String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def checkout(tenant, plan, return_url, opts \\ []) do
    currency = Billing.currency()

    with :ok <- unsubscribed(tenant.id),
         {:ok, provider} <- payments_provider(),
         amount when is_integer(amount) and amount > 0 <-
           Plan.price(plan, currency) || {:error, :unpriced},
         {:ok, price} <- Payments.price(provider, amount, currency),
         canceled = canceled_starts(tenant.id),
         {:ok, charge} <-
           Axonn.AdvisoryLock.with_lock(Subscription, lock(tenant.id), fn ->
             with :ok <- unsubscribed(tenant.id),
                  do: start_charge(tenant.id, plan, provider.id(), price, canceled)
           end),
         {:ok, %{ref: ref, redirect: redirect}} <-
           Payments.checkout(order(charge, plan, opts), return_url, save_method: true),
         {:ok, _charge} <- settle(charge, %{ref: ref}) do
      {:ok, redirect}
    end
  end

  defp payments_provider do
    case Payments.provider() do
      nil -> {:error, :payments_disabled}
      provider -> {:ok, provider}
    end
  end

  defp unsubscribed(tenant_id) do
    if live?(tenant_id), do: {:error, :already_subscribed}, else: :ok
  end

  defp live?(tenant_id) do
    Subscription
    |> Ash.Query.filter(status in ^@live)
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.exists?(authorize?: false)
  end

  defp start_charge(tenant_id, plan, provider_id, price, canceled) do
    reusable =
      tenant_id
      |> pending_starts()
      |> Enum.reject(fn charge ->
        if charge.plan_id == plan.id and charge.amount == price.amount and
             charge.currency == price.currency and not MapSet.member?(canceled, charge.id) do
          false
        else
          settle(charge, %{state: :abandoned})
          true
        end
      end)

    case reusable do
      [charge | _] ->
        {:ok, charge}

      [] ->
        Billing.open_subscription_charge(
          Map.merge(price, %{
            tenant_id: tenant_id,
            kind: :start,
            plan_id: plan.id,
            key: "start-" <> Ash.UUID.generate(),
            provider: provider_id
          }),
          tenant: tenant_id,
          authorize?: false
        )
    end
  end

  defp canceled_starts(tenant_id) do
    for charge <- pending_starts(tenant_id), not open?(charge), into: MapSet.new(), do: charge.id
  end

  defp open?(%SubscriptionCharge{ref: nil}), do: true

  defp open?(%SubscriptionCharge{ref: ref}) do
    not match?({:ok, %{status: :canceled}}, Payments.payment(ref))
  end

  defp pending_starts(tenant_id) do
    SubscriptionCharge
    |> Ash.Query.filter(kind == :start and state == :pending)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(10)
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read!(authorize?: false)
  end

  defp order(charge, plan, opts) do
    %{
      id: charge.id,
      currency: charge.currency,
      total_cents: charge.amount,
      lines: [%{name: "#{plan.key} plan, monthly", unit_cents: charge.amount, quantity: 1}],
      email: Keyword.get(opts, :email)
    }
  end

  @doc """
  Reads the payment of each checkout `tenant_id` left at the provider, for
  the return page: a paid one starts or renews the subscription even when
  the provider's notification is late, and one the tenant left unpaid is
  abandoned, so the page shows no pending upgrade.
  """
  @spec confirm_checkouts(Ash.UUID.t()) :: :ok
  def confirm_checkouts(tenant_id) do
    hosted =
      SubscriptionCharge
      |> Ash.Query.filter(state == :pending and not is_nil(ref))
      |> Ash.Query.sort(inserted_at: :desc)
      |> Ash.Query.limit(10)
      |> Ash.Query.set_tenant(tenant_id)
      |> Ash.read!(authorize?: false)

    for %{ref: ref} = charge <- hosted do
      case Payments.payment(ref) do
        {:ok, %{status: :canceled}} -> settle(charge, %{state: :abandoned})
        {:ok, %{status: :succeeded}} -> Payments.confirm(ref, orders())
        _waiting -> :ok
      end
    end

    :ok
  end

  @doc "Whether `tenant_id` has paid or may still pay a checkout not yet confirmed."
  @spec pending?(Ash.UUID.t()) :: boolean()
  def pending?(tenant_id) do
    SubscriptionCharge
    |> Ash.Query.filter(kind == :start and state == :pending and not is_nil(ref))
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.exists?(authorize?: false)
  end

  @doc "Handles the provider's payment notification for every billing order: `{status, outcome}`."
  @spec notification(Plug.Conn.t()) :: {Plug.Conn.status(), term()}
  def notification(conn), do: Payments.notification(conn, orders())

  @doc """
  The order store `AxonnPayments.Notification` confirms payments through:
  subscription charges, then credit pack purchases.
  """
  @spec orders() :: AxonnPayments.Notification.orders()
  def orders do
    packs = CreditPacks.orders()

    %{
      find: fn provider, ref ->
        case Billing.subscription_charge_by_payment(provider, ref, authorize?: false) do
          {:ok, %SubscriptionCharge{} = charge} -> {:ok, charge_order(charge)}
          _none -> packs.find.(provider, ref)
        end
      end,
      get: fn id ->
        case Ash.get(SubscriptionCharge, id, authorize?: false) do
          {:ok, charge} -> {:ok, charge_order(charge)}
          _none -> packs.get.(id)
        end
      end,
      mark_paid: fn
        %{charge: charge}, payment -> paid(charge, payment)
        purchase, payment -> packs.mark_paid.(purchase, payment)
      end
    }
  end

  defp charge_order(charge) do
    %{
      id: charge.id,
      state: charge.state,
      total_cents: charge.amount,
      currency: charge.currency,
      provider: charge.provider,
      provider_ref: charge.ref,
      charge: charge
    }
  end

  defp paid(%SubscriptionCharge{kind: :start} = charge, payment), do: start(charge, payment)

  defp paid(%SubscriptionCharge{} = charge, payment) do
    with {:ok, subscription} <- Ash.get(Subscription, charge.subscription_id, authorize?: false) do
      if charge.kind == :renewal and
           DateTime.compare(charge.period_start, subscription.current_period_end) == :lt do
        refund(charge, payment, "refunded: the period was already paid")
      else
        with {:ok, charge} <- settle(charge, %{state: :paid}) do
          case charge.kind do
            :renewal ->
              apply_renewal(subscription, Map.get(payment, :method))

            :plan_change ->
              Billing.change_subscription_plan(subscription, charge.plan_id, authorize?: false)
          end
        end
      end
    end
  end

  # Under the organization's checkout lock: a second confirmation of the same
  # payment finds the charge paid, and a payment for an organization that is
  # already subscribed is refunded.
  defp start(charge, payment) do
    Axonn.AdvisoryLock.with_lock(Subscription, lock(charge.tenant_id), fn ->
      charge = Ash.get!(SubscriptionCharge, charge.id, authorize?: false)

      cond do
        charge.state == :paid -> {:ok, charge}
        live?(charge.tenant_id) -> :refund
        true -> start_subscription(charge, payment)
      end
    end)
    |> case do
      :refund ->
        refund(charge, payment, "refunded: the organization was already subscribed")

      result ->
        Billing.broadcast(charge.tenant_id)
        result
    end
  end

  defp start_subscription(charge, payment) do
    now = DateTime.utc_now()

    Billing.start_subscription(
      %{
        tenant_id: charge.tenant_id,
        plan_id: charge.plan_id,
        provider: payment.provider,
        method_ref: Map.get(payment, :method),
        currency: charge.list_currency || charge.currency,
        current_period_start: now,
        current_period_end: next_period_end(now),
        payment_ref: payment.ref
      },
      tenant: charge.tenant_id,
      authorize?: false
    )
  end

  defp refund(charge, payment, reason) do
    money = %{amount: charge.amount, currency: charge.currency}

    with {:ok, _refund} <- Payments.refund(payment.ref, money, "refund-#{charge.id}") do
      settle(charge, %{state: :abandoned, reason: reason})
    end
  end

  @doc """
  Starts the provider's hosted checkout of what a past-due `subscription`
  owes for its next period, saving the method it is paid with for later
  renewals (`billing/FR-006`). Paying renews the subscription; coming back
  lands on `return_url`. `{:error, :nothing_due}` when it is not past due.
  """
  @spec pay_now(Subscription.t(), String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def pay_now(subscription, return_url, opts \\ [])

  def pay_now(%Subscription{status: :past_due} = subscription, return_url, opts) do
    with {:ok, subscription} <-
           Ash.get(Subscription, subscription.id, load: [:plan], authorize?: false),
         {:ok, due} <- renewal_charge(subscription),
         {:ok, charge} <- pay_now_charge(subscription, due),
         {:ok, %{ref: ref, redirect: redirect}} <-
           Payments.checkout(pay_now_order(charge, subscription, opts), return_url,
             save_method: true
           ),
         {:ok, _charge} <- settle(charge, %{ref: ref}) do
      {:ok, redirect}
    end
  end

  def pay_now(%Subscription{}, _return_url, _opts), do: {:error, :nothing_due}

  defp pay_now_charge(subscription, due) do
    Billing.open_subscription_charge(
      %{
        tenant_id: subscription.tenant_id,
        subscription_id: subscription.id,
        kind: :renewal,
        plan_id: due.plan_id,
        key: "paynow-" <> Ash.UUID.generate(),
        period_start: due.period_start,
        attempt: due.attempt,
        amount: due.amount,
        overage_credits: due.overage_credits,
        overage_amount: due.overage_amount,
        currency: due.currency,
        list_amount: due.list_amount,
        list_currency: due.list_currency,
        rate: due.rate,
        provider: Payments.provider().id()
      },
      tenant: subscription.tenant_id,
      authorize?: false
    )
  end

  defp pay_now_order(charge, subscription, opts) do
    %{
      id: charge.id,
      currency: charge.currency,
      total_cents: charge.amount,
      lines: [
        %{
          name: "#{subscription.plan.key} plan, monthly; #{description(charge)}",
          unit_cents: charge.amount,
          quantity: 1
        }
      ],
      email: Keyword.get(opts, :email)
    }
  end

  @doc "The end of a monthly period starting at `start`."
  @spec next_period_end(DateTime.t()) :: DateTime.t()
  def next_period_end(start), do: AxonnPayments.Period.shift(start, 1, "month")

  @doc """
  Charges `subscription`'s next period once it is due (`billing/FR-004`):
  the plan's price plus the closed period's overage, under the key of the
  period and the attempt, then applies the answer through `renew`. Not yet
  due, ended, or still owned by a provider, it is returned unchanged.
  """
  @spec renew(Subscription.t(), DateTime.t()) :: {:ok, Subscription.t()} | {:error, term()}
  def renew(%Subscription{} = subscription, now \\ DateTime.utc_now()) do
    with {:ok, subscription} <-
           Ash.get(Subscription, subscription.id, load: [:plan], authorize?: false) do
      if due?(subscription, now) do
        with {:ok, charge} <- renewal_charge(subscription),
             {:ok, _charge} <- charge(charge, subscription, subscription.id),
             do: apply_renewal(subscription, nil)
      else
        {:ok, subscription}
      end
    end
  end

  defp apply_renewal(subscription, method) do
    params = if is_binary(method), do: %{method_ref: method}, else: %{}
    Billing.renew_subscription(subscription, params, authorize?: false)
  end

  @doc "Whether `subscription` is the platform's to renew and its charge is due at `now`."
  @spec due?(Subscription.t(), DateTime.t()) :: boolean()
  def due?(subscription, now) do
    owned?(subscription) and subscription.status in [:active, :past_due] and
      DateTime.compare(now, subscription.current_period_end) != :lt and
      (is_nil(subscription.retry_at) or not is_nil(subscription.action_url) or
         DateTime.compare(now, subscription.retry_at) != :lt)
  end

  @doc "Whether the platform, not a provider, renews `subscription`."
  @spec owned?(Subscription.t()) :: boolean()
  def owned?(subscription),
    do: is_nil(subscription.subscription_ref) or not is_nil(subscription.converted_at)

  defp renewal_charge(subscription) do
    period_start = subscription.current_period_end
    attempt = subscription.renewal_attempt
    plan = subscription.plan
    {credits, overage} = overage(subscription, plan, period_start)

    price =
      if subscription.cancel_at_period_end,
        do: 0,
        else: Plan.price(plan, subscription.currency) || 0

    with {:ok, charged} <- charged(subscription, price + overage) do
      Billing.open_subscription_charge(
        Map.merge(charged, %{
          tenant_id: subscription.tenant_id,
          subscription_id: subscription.id,
          kind: :renewal,
          plan_id: plan.id,
          key: Renewal.key(subscription.id, period_start, attempt),
          period_start: period_start,
          attempt: attempt,
          overage_credits: credits,
          overage_amount: overage,
          provider: subscription.provider
        }),
        tenant: subscription.tenant_id,
        authorize?: false
      )
    end
  end

  # `amount` of the subscription's listed currency as its provider charges it.
  defp charged(subscription, amount) do
    case AxonnPayments.Provider.fetch(subscription.provider) do
      {:ok, provider} ->
        Payments.price(provider, amount, subscription.currency)

      :error ->
        {:ok,
         %{
           amount: amount,
           currency: subscription.currency,
           list_amount: nil,
           list_currency: nil,
           rate: nil
         }}
    end
  end

  # Counted once per period, on its first attempt; later attempts charge the
  # same overage.
  defp overage(subscription, plan, period_start) do
    first =
      SubscriptionCharge
      |> Ash.Query.filter(
        subscription_id == ^subscription.id and kind == :renewal and
          period_start == ^period_start and attempt == 1
      )
      |> Ash.Query.set_tenant(subscription.tenant_id)
      |> Ash.read_one!(authorize?: false)

    case first do
      %SubscriptionCharge{} = charge -> {charge.overage_credits, charge.overage_amount}
      nil -> count_overage(subscription, plan)
    end
  end

  defp count_overage(_subscription, %Plan{included_tokens: nil}), do: {0, 0}

  defp count_overage(subscription, plan) do
    tenant_id = subscription.tenant_id
    from = subscription.current_period_start
    per_credit = Axonn.Tenancy.Plans.tokens_per_credit()
    _ = Billing.PeriodStanding.of(tenant_id)

    case Axonn.Metering.period_totals(
           to_string(tenant_id),
           from,
           subscription.current_period_end,
           authorize?: false
         ) do
      {:ok, totals} ->
        drawn = CreditPacks.drawn(tenant_id, from) * per_credit
        tokens = max(Map.get(totals, :platform_supplied, 0) - plan.included_tokens - drawn, 0)
        credits = div(tokens, per_credit)
        {credits, credits * (Plan.overage_price(plan, subscription.currency) || 0)}

      {:error, reason} ->
        raise ArgumentError, "period totals of #{tenant_id} unreadable: #{inspect(reason)}"
    end
  end

  # Asks the provider for `charge` once and records its answer on the row.
  # A charge already answered is not asked again.
  defp charge(%SubscriptionCharge{state: state} = charge, _subscription, _key_id)
       when state in [:paid, :declined, :mismatch, :abandoned],
       do: {:ok, charge}

  defp charge(%SubscriptionCharge{amount: 0} = charge, _subscription, _key_id),
    do: settle(charge, %{state: :paid})

  defp charge(charge, subscription, key_id) do
    case provider_for(subscription) do
      {:ok, provider} ->
        record = fn step, changes ->
          with {:ok, recorded} <- settle(charge, recorded(changes)),
               do: {:ok, %{step | ref: recorded.ref}}
        end

        provider
        |> Renewal.step(step_charge(charge, subscription, key_id), record)
        |> outcome(charge)

      {:error, reason} ->
        settle(charge, %{state: :declined, reason: reason})
    end
  end

  defp provider_for(subscription) do
    case Payments.provider() do
      nil ->
        {:error, "payments are not set up"}

      provider ->
        if provider.id() == subscription.provider,
          do: {:ok, provider},
          else: {:error, "the saved payment method is at #{subscription.provider}"}
    end
  end

  defp recorded(%{status: status} = changes),
    do: changes |> Map.delete(:status) |> Map.put(:state, status)

  defp recorded(changes), do: changes

  defp step_charge(charge, subscription, key_id) do
    %{
      id: charge.id,
      subscription_id: key_id,
      period_start: charge.period_start,
      attempt: charge.attempt,
      method: subscription.method_ref,
      amount: charge.amount,
      currency: charge.currency,
      ref: charge.ref,
      description: description(charge),
      return_url: billing_page()
    }
  end

  defp billing_page do
    case Axonn.Config.get_env(:axonn, :identity_base_url) do
      url when is_binary(url) and url != "" ->
        String.trim_trailing(url, "/") <> "/workspace/organization/settings?section=billing"

      _unset ->
        nil
    end
  end

  defp description(%{kind: :plan_change}), do: "Plan change"

  defp description(%{overage_amount: 0}), do: "Subscription"

  defp description(charge),
    do: "Subscription; overage of #{charge.overage_credits} credits"

  defp outcome({:paid, _step}, charge), do: settle(charge, %{state: :paid})
  defp outcome({:pending, _step}, charge), do: {:ok, charge}

  defp outcome({:declined, _step, reason}, charge),
    do: settle(charge, %{state: :declined, reason: reason})

  defp outcome({:mismatch, _step, _payment}, charge), do: settle(charge, %{state: :mismatch})

  defp outcome({:requires_action, _step, url}, charge),
    do: settle(charge, %{state: :requires_action, action_url: url})

  defp outcome({:error, reason}, _charge), do: {:error, reason}

  @doc """
  Moves `subscription` to `plan` (`billing/FR-003`): the prorated difference
  for what is left of the period is charged to the saved method, and the
  plan changes once that charge is paid. A change that costs nothing applies
  at once. A charge not paid leaves the plan as it was and answers
  `{:declined, reason}`, `{:requires_action, url}` or `:pending`. `opts`:
  `key` names the request in the charge's key, for one an operator made.
  """
  @spec change_plan(Subscription.t(), Plan.t(), DateTime.t(), keyword()) ::
          {:ok, Subscription.t()} | {:error, term()}
  def change_plan(
        %Subscription{} = subscription,
        %Plan{} = plan,
        now \\ DateTime.utc_now(),
        opts \\ []
      ) do
    with {:ok, subscription} <-
           Ash.get(Subscription, subscription.id, load: [:plan], authorize?: false) do
      case upgrade_amount(subscription, plan, now) do
        0 ->
          Billing.change_subscription_plan(subscription, plan.id, authorize?: false)

        amount ->
          key_id =
            Keyword.get_lazy(opts, :key, fn ->
              "#{subscription.id}-plan-#{subscription.plan_id}-#{plan.id}"
            end)

          with {:ok, charge} <- plan_change_charge(subscription, plan, amount, key_id),
               {:ok, charge} <- charge(charge, subscription, key_id) do
            case charge.state do
              :paid -> Billing.change_subscription_plan(subscription, plan.id, authorize?: false)
              :declined -> {:error, {:declined, charge.reason}}
              :requires_action -> {:error, {:requires_action, charge.action_url}}
              :mismatch -> {:error, :mismatch}
              _pending -> {:error, :pending}
            end
          end
      end
    end
  end

  @doc "What moving `subscription` (its plan loaded) to `plan` charges at `now`."
  @spec upgrade_amount(Subscription.t(), Plan.t(), DateTime.t()) :: non_neg_integer()
  def upgrade_amount(subscription, plan, now) do
    from = subscription.current_period_start
    to = subscription.current_period_end

    Proration.upgrade(
      Plan.price(subscription.plan, subscription.currency) || 0,
      Plan.price(plan, subscription.currency) || 0,
      DateTime.diff(to, now, :second),
      max(DateTime.diff(to, from, :second), 1)
    )
  end

  defp plan_change_charge(subscription, plan, amount, key_id) do
    period_start = subscription.current_period_start

    declined =
      SubscriptionCharge
      |> Ash.Query.filter(
        subscription_id == ^subscription.id and kind == :plan_change and plan_id == ^plan.id and
          period_start == ^period_start and state == :declined
      )
      |> Ash.Query.set_tenant(subscription.tenant_id)
      |> Ash.count!(authorize?: false)

    attempt = declined + 1

    with {:ok, charged} <- charged(subscription, amount) do
      Billing.open_subscription_charge(
        Map.merge(charged, %{
          tenant_id: subscription.tenant_id,
          subscription_id: subscription.id,
          kind: :plan_change,
          plan_id: plan.id,
          key: Renewal.key(key_id, period_start, attempt),
          period_start: period_start,
          attempt: attempt,
          provider: subscription.provider
        }),
        tenant: subscription.tenant_id,
        authorize?: false
      )
    end
  end

  @doc "Ends `subscription` at its period end; the last overage is charged then."
  @spec cancel(Subscription.t()) :: {:ok, Subscription.t()} | {:error, term()}
  def cancel(%Subscription{} = subscription),
    do: Billing.cancel_subscription(subscription, authorize?: false)

  @doc """
  Credits `amount` back to the customer of `subscription`, as a refund of
  its latest paid charge under `key`. More than that charge took is refused.
  """
  @spec credit(Subscription.t(), pos_integer(), String.t()) :: {:ok, map()} | {:error, term()}
  def credit(%Subscription{} = subscription, amount, key) do
    SubscriptionCharge
    |> Ash.Query.filter(
      subscription_id == ^subscription.id and state == :paid and not is_nil(ref)
    )
    |> Ash.Query.sort(paid_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.Query.set_tenant(subscription.tenant_id)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, %SubscriptionCharge{amount: paid} = charge} when paid >= amount ->
        Payments.refund(charge.ref, %{amount: amount, currency: charge.currency}, "credit-#{key}")

      {:ok, %SubscriptionCharge{amount: paid}} ->
        {:error, "the latest payment was #{paid}; credit at most that"}

      {:ok, nil} ->
        {:error, "the subscription has no payment to credit"}

      {:error, error} ->
        {:error, error}
    end
  end

  @doc """
  Renews every subscription due at `now` and records consumption that
  arrived after its period was charged as an accounting gap. Run hourly by
  `Axonn.Billing.Workers.RenewalSweep`, beside each subscription's own job.
  """
  @spec sweep(DateTime.t()) :: :ok
  def sweep(now \\ DateTime.utc_now()) do
    Subscription
    |> Ash.Query.filter(
      status in [:active, :past_due] and current_period_end <= ^now and
        (is_nil(subscription_ref) or not is_nil(converted_at)) and
        (is_nil(retry_at) or retry_at <= ^now or not is_nil(action_url))
    )
    |> Ash.read!(authorize?: false)
    |> Enum.each(fn subscription ->
      case renew(subscription, now) do
        {:ok, _subscription} ->
          :ok

        {:error, reason} ->
          Logger.error("billing: renewal of #{subscription.id} failed: #{inspect(reason)}")
      end
    end)

    record_late(now)
  end

  # Platform-funded consumption of a charged period recorded after its
  # overage was counted: an accounting gap, never a second charge.
  defp record_late(now) do
    SubscriptionCharge
    |> Ash.Query.filter(
      kind == :renewal and attempt == 1 and inserted_at >= ^DateTime.add(now, -@late_days, :day)
    )
    |> Ash.read!(authorize?: false)
    |> Enum.each(&record_late_for/1)
  end

  defp record_late_for(charge) do
    tenant_ref = to_string(charge.tenant_id)

    late =
      Axonn.Metering.ConsumptionRecord
      |> Ash.Query.filter(
        tenant_ref == ^tenant_ref and funding_source == :platform_supplied and
          occurred_at < ^charge.period_start and inserted_at >= ^charge.inserted_at
      )
      |> Ash.Query.select([:id, :occurred_at, :quantity])
      |> Ash.read!(authorize?: false)

    ids = Enum.map(late, &to_string(&1.id))

    recorded =
      Axonn.Metering.AccountingGap
      |> Ash.Query.filter(
        source == "billing" and reason == :late_for_closed_period and source_event_id in ^ids
      )
      |> Ash.Query.select([:source_event_id])
      |> Ash.read!(authorize?: false)
      |> MapSet.new(& &1.source_event_id)

    late
    |> Enum.reject(&MapSet.member?(recorded, to_string(&1.id)))
    |> Enum.each(fn record ->
      Axonn.Metering.record_accounting_gap!(
        %{
          source: "billing",
          source_event_id: to_string(record.id),
          tenant_ref: tenant_ref,
          reason: :late_for_closed_period,
          reason_detail: "#{record.quantity} tokens recorded after the period was charged",
          occurred_at: record.occurred_at
        },
        authorize?: false
      )
    end)
  end

  @doc "Schedules `subscription`'s renewal job for its next due time."
  @spec schedule(Subscription.t()) :: {:ok, Oban.Job.t()} | :ok | {:error, term()}
  def schedule(%Subscription{status: status} = subscription) when status in [:active, :past_due],
    do:
      Workers.Renew.schedule(
        subscription.id,
        subscription.retry_at || subscription.current_period_end
      )

  def schedule(%Subscription{}), do: :ok

  defp settle(charge, changes),
    do: Billing.settle_subscription_charge(charge, changes, authorize?: false)

  defp lock(tenant_id), do: {@lock_namespace, to_string(tenant_id)}
end
