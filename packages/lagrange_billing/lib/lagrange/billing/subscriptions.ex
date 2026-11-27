defmodule Lagrange.Billing.Subscriptions do
  @moduledoc """
  The subscription lifecycle the platform runs itself over
  `Lagrange.Billing.Payments` (`billing/FR-003` to `FR-006`): the hosted
  checkout that starts a subscription, the renewal charge with its overage
  line, the past-due schedule, plan changes and cancellation. Every charge is
  a `SubscriptionCharge` recorded before the provider is asked, under the key
  `LagrangePayments.Renewal` derives, and the subscription moves only through
  its own actions once the charge is confirmed paid.
  """

  require Ash.Query
  require Logger

  alias Lagrange.Billing
  alias Lagrange.Billing.{CreditPacks, Payments, Plan, Subscription, SubscriptionCharge}
  alias Lagrange.Billing.Workers
  alias LagrangePayments.{Proration, Provider, Renewal}

  @lock_namespace 0x4158_4E32
  @live [:active, :past_due, :trialing, :incomplete]
  @late_days 35
  @prepaid_notice_days 7

  @doc """
  Starts the hosted checkout of `plan` for `tenant` and returns its
  redirect. Coming back lands on `return_url`. A provider that keeps cards
  saves the payment method; through one that does not, the subscription is
  prepaid (`billing/FR-029`). An organization with a live subscription is
  refused with `:already_subscribed`; a checkout left open for the same plan
  is reused. `opts`: `email` for the provider's receipt, `provider` the id
  of the offered provider the tenant chose (`billing/FR-030`).

  The provider is asked with no transaction open (`billing/FR-027`): which
  pending starts it canceled is read first, the charge is chosen under the
  tenant's lock and committed, then the provider starts the checkout, keyed
  by the charge, so two checkouts sharing a charge share its session.
  """
  @spec checkout(map(), Plan.t(), String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def checkout(tenant, plan, return_url, opts \\ []) do
    currency = Billing.currency()

    with :ok <- unsubscribed(tenant.id),
         {:ok, provider} <- chosen_provider(opts[:provider]),
         amount when is_integer(amount) and amount > 0 <-
           Plan.price(plan, currency) || {:error, :unpriced},
         {:ok, price} <- Payments.price(provider, amount, currency),
         canceled = canceled_starts(tenant.id),
         {:ok, charge} <-
           Lagrange.AdvisoryLock.with_lock(Subscription, lock(tenant.id), fn ->
             with :ok <- unsubscribed(tenant.id),
                  do: start_charge(tenant.id, plan, provider.id(), price, canceled)
           end),
         {:ok, %{ref: ref, redirect: redirect}} <-
           Payments.checkout(order(charge, plan, opts), return_url,
             save_method: Provider.recurring?(provider),
             provider: provider
           ),
         {:ok, _charge} <- settle(charge, %{ref: ref}) do
      {:ok, redirect}
    end
  end

  defp chosen_provider(nil) do
    case Payments.provider() do
      nil -> {:error, :payments_disabled}
      provider -> {:ok, provider}
    end
  end

  defp chosen_provider(id) do
    case Payments.offered_provider(to_string(id)) do
      nil -> {:error, :payments_disabled}
      provider -> {:ok, provider}
    end
  end

  defp at(%{provider: id}), do: [provider: Payments.offered_provider(id)]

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

  defp open?(%SubscriptionCharge{ref: ref} = charge) do
    not match?({:ok, %{status: :canceled}}, Payments.payment(ref, at(charge)))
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
  abandoned, so the page shows no pending upgrade. A payment the provider
  declined with a reason keeps that reason on its charge and answers
  `{:declined, reason}`.
  """
  @spec confirm_checkouts(Ash.UUID.t()) :: :ok | {:declined, String.t()}
  def confirm_checkouts(tenant_id) do
    SubscriptionCharge
    |> Ash.Query.filter(state == :pending and not is_nil(ref))
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(10)
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read!(authorize?: false)
    |> Enum.reduce(:ok, fn %{ref: ref} = charge, result ->
      case Payments.payment(ref, at(charge)) do
        {:ok, %{status: :canceled} = payment} ->
          declined(charge, payment[:reason], result)

        {:ok, %{status: :succeeded}} ->
          Payments.confirm(ref, orders(), at(charge))
          result

        _waiting ->
          result
      end
    end)
  end

  defp declined(charge, nil, result) do
    settle(charge, %{state: :abandoned})
    result
  end

  defp declined(charge, reason, result) do
    Logger.warning(
      "#{charge.provider} declined #{charge.kind} charge #{charge.id} of tenant #{charge.tenant_id}: #{reason}"
    )

    settle(charge, %{state: :abandoned, reason: reason})
    if result == :ok, do: {:declined, reason}, else: result
  end

  @doc "Whether `tenant_id` has paid or may still pay a checkout not yet confirmed."
  @spec pending?(Ash.UUID.t()) :: boolean()
  def pending?(tenant_id) do
    SubscriptionCharge
    |> Ash.Query.filter(kind == :start and state == :pending and not is_nil(ref))
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.exists?(authorize?: false)
  end

  @doc """
  Handles a provider's payment notification for every billing order:
  `{status, outcome}`. The provider is the offered one the path's `source`
  names, else the release's.
  """
  @spec notification(Plug.Conn.t()) :: {Plug.Conn.status(), term()}
  def notification(conn) do
    opts =
      case Payments.offered_provider(conn.path_params["source"]) do
        nil -> []
        provider -> [provider: provider]
      end

    Payments.notification(conn, orders(), opts)
  end

  @doc """
  The order store `LagrangePayments.Notification` confirms payments through:
  subscription charges, then credit pack purchases.
  """
  @spec orders() :: LagrangePayments.Notification.orders()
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
           (DateTime.compare(charge.period_start, subscription.current_period_end) == :lt or
              paid_renewal?(subscription, charge)) do
        refund(charge, payment, "refunded: the period was already paid")
      else
        with {:ok, charge} <- settle(charge, %{state: :paid}) do
          case charge.kind do
            :renewal ->
              close_open_renewal(subscription, charge)

              if DateTime.compare(charge.period_start, DateTime.utc_now()) == :gt,
                do: {:ok, subscription},
                else: apply_renewal(subscription, Map.get(payment, :method))

            :plan_change ->
              Billing.change_subscription_plan(subscription, charge.plan_id, authorize?: false)
          end
        end
      end
    end
  end

  defp paid_renewal?(subscription, charge) do
    period_start = charge.period_start

    SubscriptionCharge
    |> Ash.Query.filter(
      subscription_id == ^subscription.id and kind == :renewal and
        period_start == ^period_start and state == :paid and id != ^charge.id
    )
    |> Ash.Query.set_tenant(subscription.tenant_id)
    |> Ash.exists?(authorize?: false)
  end

  defp close_open_renewal(subscription, paid) do
    case open_renewal(subscription) do
      %SubscriptionCharge{id: id} = open when id != paid.id ->
        settle(open, %{state: :abandoned, reason: "paid through its pay link"})

      _none ->
        :ok
    end
  end

  # Under the organization's checkout lock: a second confirmation of the same
  # payment finds the charge paid, and a payment for an organization that is
  # already subscribed is refunded.
  defp start(charge, payment) do
    Lagrange.AdvisoryLock.with_lock(Subscription, lock(charge.tenant_id), fn ->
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

    with {:ok, _refund} <- Payments.refund(payment.ref, money, "refund-#{charge.id}", at(charge)) do
      settle(charge, %{state: :abandoned, reason: reason})
    end
  end

  @doc """
  Starts the hosted checkout of what `subscription` owes for its next
  period, when it is past due or its prepaid period's payment is open
  (`billing/FR-006`, `billing/FR-029`), through its own provider while that
  one is offered. Each call starts a fresh page, so an expired one is
  replaced. A provider that keeps cards saves the method for later
  renewals. Paying renews the subscription; coming back lands on
  `return_url`. `{:error, :nothing_due}` when nothing is owed. `opts`:
  `email`, and `provider`, the tenant's choice once the subscription's own
  provider is gone (`billing/FR-030`).
  """
  @spec pay_now(Subscription.t(), String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def pay_now(%Subscription{} = subscription, return_url, opts \\ []) do
    with {:ok, subscription} <-
           Ash.get(Subscription, subscription.id, load: [:plan], authorize?: false),
         true <- owing?(subscription) || {:error, :nothing_due},
         {:ok, provider} <- paying_provider(subscription, opts),
         {:ok, due} <- due(subscription, provider),
         {:ok, charge} <- pay_now_charge(subscription, due, provider),
         {:ok, %{ref: ref, redirect: redirect}} <-
           Payments.checkout(pay_now_order(charge, subscription, opts), return_url,
             save_method: Provider.recurring?(provider),
             provider: provider
           ),
         {:ok, _charge} <- settle(charge, %{ref: ref}) do
      {:ok, redirect}
    end
  end

  defp owing?(%Subscription{status: :past_due}), do: true
  defp owing?(subscription), do: open_renewal(subscription) != nil

  @doc "The renewal of `subscription`'s next period waiting for the tenant to pay it, or nil."
  @spec open_renewal(Subscription.t()) :: SubscriptionCharge.t() | nil
  def open_renewal(%Subscription{} = subscription) do
    period_start = subscription.current_period_end

    SubscriptionCharge
    |> Ash.Query.filter(
      subscription_id == ^subscription.id and kind == :renewal and
        period_start == ^period_start and state == :requires_action
    )
    |> Ash.Query.limit(1)
    |> Ash.Query.set_tenant(subscription.tenant_id)
    |> Ash.read_one!(authorize?: false)
  end

  defp paying_provider(subscription, opts) do
    case Payments.offered_provider(subscription.provider) do
      nil -> chosen_provider(opts[:provider])
      provider -> {:ok, provider}
    end
  end

  defp pay_now_charge(subscription, due, provider) do
    Billing.open_subscription_charge(
      Map.merge(due, %{
        tenant_id: subscription.tenant_id,
        subscription_id: subscription.id,
        kind: :renewal,
        key: "paynow-" <> Ash.UUID.generate(),
        period_start: subscription.current_period_end,
        attempt: subscription.renewal_attempt,
        provider: provider.id()
      }),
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
  def next_period_end(start), do: LagrangePayments.Period.shift(start, 1, "month")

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
             {:ok, charge} <- collect(charge, subscription) do
          remind(charge, :end)
          apply_renewal(subscription, nil)
        end
      else
        {:ok, subscription}
      end
    end
  end

  defp collect(charge, subscription) do
    if prepaid?(subscription),
      do: open_pay_link(charge),
      else: charge(charge, subscription, subscription.id)
  end

  @doc "Whether `subscription` is paid one period at a time on the provider's page: it saved no method."
  @spec prepaid?(Subscription.t()) :: boolean()
  def prepaid?(%Subscription{method_ref: method}), do: is_nil(method)

  # The tenant pays a prepaid period through `/billing/pay/:charge_id`,
  # which starts a fresh hosted page each time.
  defp open_pay_link(%SubscriptionCharge{state: :pending, amount: 0} = charge),
    do: settle(charge, %{state: :paid})

  defp open_pay_link(%SubscriptionCharge{state: :pending} = charge),
    do: settle(charge, %{state: :requires_action, action_url: pay_link(charge)})

  defp open_pay_link(charge), do: {:ok, charge}

  @doc "The address that starts the payment of `charge` on its provider's page."
  @spec pay_link(SubscriptionCharge.t()) :: String.t()
  def pay_link(%SubscriptionCharge{id: id}) do
    case Lagrange.Config.get_env(:lagrange_kernel, :identity_base_url) do
      url when is_binary(url) and url != "" ->
        String.trim_trailing(url, "/") <> "/billing/pay/" <> id

      _unset ->
        "/billing/pay/" <> id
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
    with {:ok, due} <- due(subscription) do
      Billing.open_subscription_charge(
        Map.merge(due, %{
          tenant_id: subscription.tenant_id,
          subscription_id: subscription.id,
          kind: :renewal,
          key:
            Renewal.key(
              subscription.id,
              subscription.current_period_end,
              subscription.renewal_attempt
            ),
          period_start: subscription.current_period_end,
          attempt: subscription.renewal_attempt,
          provider: subscription.provider
        }),
        tenant: subscription.tenant_id,
        authorize?: false
      )
    end
  end

  # What the next period costs: its plan's price (the plan a prepaid
  # downgrade moves to, if one is set) plus the closed period's overage, as
  # `provider` charges it.
  defp due(subscription, provider \\ nil) do
    period_start = subscription.current_period_end
    plan = next_plan(subscription) || subscription.plan
    {credits, overage} = overage(subscription, subscription.plan, period_start)

    price =
      if subscription.cancel_at_period_end,
        do: 0,
        else: Plan.price(plan, subscription.currency) || 0

    with {:ok, charged} <- charged(subscription, price + overage, provider) do
      {:ok,
       Map.merge(charged, %{
         plan_id: plan.id,
         overage_credits: credits,
         overage_amount: overage
       })}
    end
  end

  # `amount` of the subscription's listed currency as its provider charges it.
  defp charged(subscription, amount, provider \\ nil) do
    case provider || charging_provider(subscription) do
      nil ->
        {:ok,
         %{
           amount: amount,
           currency: subscription.currency,
           list_amount: nil,
           list_currency: nil,
           rate: nil
         }}

      provider ->
        Payments.price(provider, amount, subscription.currency)
    end
  end

  defp charging_provider(subscription) do
    Payments.offered_provider(subscription.provider) ||
      case Provider.fetch(subscription.provider) do
        {:ok, provider} -> provider
        :error -> nil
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
      |> Ash.Query.sort(inserted_at: :asc)
      |> Ash.Query.limit(1)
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
    per_credit = Lagrange.Tenancy.Plans.tokens_per_credit()
    _ = Billing.PeriodStanding.of(tenant_id)

    case Lagrange.Metering.period_totals(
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
    case Payments.offered_provider(subscription.provider) do
      nil ->
        {:error, "the saved payment method is at #{subscription.provider}, which is not set up"}

      provider ->
        {:ok, provider}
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
    case Lagrange.Config.get_env(:lagrange_kernel, :identity_base_url) do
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
  `{:declined, reason}`, `{:requires_action, url}` or `:pending`.

  A prepaid subscription (`billing/FR-029`) pays an upgrade on the
  provider's page, answering `{:requires_action, redirect}`, and moves to a
  cheaper plan at its period's end. `opts`: `key` names the request in the
  charge's key, for one an operator made; `return_url`, `email` and
  `provider` for the provider's page.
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
        0 when subscription.plan_id != plan.id ->
          if prepaid?(subscription),
            do: schedule_plan(subscription, plan),
            else: Billing.change_subscription_plan(subscription, plan.id, authorize?: false)

        0 ->
          with {:ok, _none} <- schedule_plan(subscription, nil), do: {:ok, subscription}

        amount ->
          if prepaid?(subscription),
            do: change_plan_on_page(subscription, plan, amount, opts),
            else: change_plan_charged(subscription, plan, amount, opts)
      end
    end
  end

  defp change_plan_charged(subscription, plan, amount, opts) do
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

  # A prepaid upgrade is paid on the provider's page and applies once
  # confirmed paid (`billing/FR-029`).
  defp change_plan_on_page(subscription, plan, amount, opts) do
    key_id = "#{subscription.id}-plan-#{subscription.plan_id}-#{plan.id}"

    with {:ok, provider} <- paying_provider(subscription, opts),
         {:ok, charge} <- plan_change_charge(subscription, plan, amount, key_id),
         {:ok, %{ref: ref, redirect: redirect}} <-
           Payments.checkout(
             plan_change_order(charge, plan, opts),
             Keyword.get(opts, :return_url) || billing_page() || "/",
             save_method: Provider.recurring?(provider),
             provider: provider
           ),
         {:ok, _charge} <- settle(charge, %{ref: ref}) do
      {:error, {:requires_action, redirect}}
    end
  end

  defp plan_change_order(charge, plan, opts) do
    %{
      id: charge.id,
      attempt: charge.attempt,
      currency: charge.currency,
      total_cents: charge.amount,
      lines: [
        %{name: "#{plan.key} plan, rest of the period", unit_cents: charge.amount, quantity: 1}
      ],
      email: Keyword.get(opts, :email)
    }
  end

  # A prepaid downgrade applies at the period's end: the next period is
  # charged at `plan`, marked by a free plan change dated that end. Nil
  # clears it.
  defp schedule_plan(subscription, plan) do
    period_start = subscription.current_period_end

    SubscriptionCharge
    |> Ash.Query.filter(
      subscription_id == ^subscription.id and kind == :plan_change and
        period_start == ^period_start and state == :pending and amount == 0
    )
    |> Ash.Query.set_tenant(subscription.tenant_id)
    |> Ash.read!(authorize?: false)
    |> Enum.each(&settle(&1, %{state: :abandoned, reason: "replaced"}))

    case plan do
      nil ->
        {:ok, nil}

      plan ->
        with {:ok, _marker} <-
               Billing.open_subscription_charge(
                 %{
                   tenant_id: subscription.tenant_id,
                   subscription_id: subscription.id,
                   kind: :plan_change,
                   plan_id: plan.id,
                   key: "next-plan-" <> Ash.UUID.generate(),
                   period_start: period_start,
                   attempt: 1,
                   amount: 0,
                   currency: subscription.currency,
                   provider: subscription.provider
                 },
                 tenant: subscription.tenant_id,
                 authorize?: false
               ),
             do: {:ok, subscription}
    end
  end

  @doc "The plan `subscription` moves to at its period's end, or nil when it stays."
  @spec next_plan(Subscription.t()) :: Plan.t() | nil
  def next_plan(%Subscription{} = subscription) do
    period_start = subscription.current_period_end

    SubscriptionCharge
    |> Ash.Query.filter(
      subscription_id == ^subscription.id and kind == :plan_change and
        period_start == ^period_start and state == :pending and amount == 0
    )
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.Query.set_tenant(subscription.tenant_id)
    |> Ash.read_one!(authorize?: false)
    |> case do
      nil -> nil
      marker -> Ash.get!(Plan, marker.plan_id, authorize?: false)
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

    closed =
      SubscriptionCharge
      |> Ash.Query.filter(
        subscription_id == ^subscription.id and kind == :plan_change and plan_id == ^plan.id and
          period_start == ^period_start and state in [:declined, :abandoned]
      )
      |> Ash.Query.set_tenant(subscription.tenant_id)
      |> Ash.count!(authorize?: false)

    attempt = closed + 1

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
        Payments.refund(
          charge.ref,
          %{amount: amount, currency: charge.currency},
          "credit-#{key}",
          at(charge)
        )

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
  `Lagrange.Billing.Workers.RenewalSweep`, beside each subscription's own job.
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

    open_prepaid(now)
    record_late(now)
  end

  # A prepaid period's payment opens a week before its end, and its members
  # are reminded then, a day before, and at the end (`billing/FR-029`).
  defp open_prepaid(now) do
    notice = DateTime.add(now, @prepaid_notice_days, :day)

    Subscription
    |> Ash.Query.filter(
      status == :active and is_nil(method_ref) and is_nil(subscription_ref) and
        not cancel_at_period_end and current_period_end > ^now and
        current_period_end <= ^notice
    )
    |> Ash.Query.load(:plan)
    |> Ash.read!(authorize?: false)
    |> Enum.each(fn subscription ->
      with {:ok, charge} <- renewal_charge(subscription),
           {:ok, charge} <- open_pay_link(charge) do
        remind(charge, milestone(subscription, now))
      else
        {:error, reason} ->
          Logger.error(
            "billing: opening the payment of #{subscription.id} failed: #{inspect(reason)}"
          )
      end
    end)
  end

  defp milestone(subscription, now) do
    if DateTime.diff(subscription.current_period_end, now, :hour) <= 24, do: :day, else: :week
  end

  defp remind(%SubscriptionCharge{state: :requires_action} = charge, milestone),
    do: Workers.RemindPaymentDue.remind(charge, milestone)

  defp remind(_charge, _milestone), do: :ok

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
      Lagrange.Metering.ConsumptionRecord
      |> Ash.Query.filter(
        tenant_ref == ^tenant_ref and funding_source == :platform_supplied and
          occurred_at < ^charge.period_start and inserted_at >= ^charge.inserted_at
      )
      |> Ash.Query.select([:id, :occurred_at, :quantity])
      |> Ash.read!(authorize?: false)

    ids = Enum.map(late, &to_string(&1.id))

    recorded =
      Lagrange.Metering.AccountingGap
      |> Ash.Query.filter(
        source == "billing" and reason == :late_for_closed_period and source_event_id in ^ids
      )
      |> Ash.Query.select([:source_event_id])
      |> Ash.read!(authorize?: false)
      |> MapSet.new(& &1.source_event_id)

    late
    |> Enum.reject(&MapSet.member?(recorded, to_string(&1.id)))
    |> Enum.each(fn record ->
      Lagrange.Metering.record_accounting_gap!(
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
