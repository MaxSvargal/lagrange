defmodule Axonn.Billing do
  @moduledoc """
  Plans, the tenant's subscription at a payment provider, and overage
  reporting.

  Money moves only at the provider. The platform stores opaque references,
  mirrors what the provider's signed events say, and reports platform-funded
  tokens above a plan's allowance with an idempotency key. The provider is a
  module implementing `Axonn.Billing.Provider`: the product's declared
  `payments`, switched on by its credentials in runtime configuration,

      config :axonn, Axonn.Billing,
        secret_key: %Axonn.Billing.Secret{},
        webhook_secret: %Axonn.Billing.Secret{}

  A configured `provider:` is used instead of the declared one. With neither
  a provider nor a key configured billing is off: the webhook route answers
  404, nothing is reported, and every tenant keeps its plan.
  """
  use Ash.Domain, otp_app: :axonn

  require Ash.Query

  alias Axonn.Billing.BillingAccount
  alias Axonn.Billing.Plan
  alias Axonn.Billing.ProviderEvent
  alias Axonn.Billing.Subscription

  @checkout_lock_namespace 0x4158_4E32
  @checkout_blocking_statuses [:active, :past_due, :trialing, :incomplete]

  resources do
    resource Plan do
      define(:seed_plan, action: :seed)
      define(:list_plans, action: :read)
      define(:get_plan, action: :read, get_by: [:id])
    end

    resource BillingAccount do
      define(:record_billing_account, action: :ensure)
    end

    resource Subscription do
      define(:get_subscription, action: :read, get_by: [:id])
      define(:unended_subscriptions, action: :unended_for_tenant, args: [:tenant_id])
      define(:start_subscription, action: :start)
      define(:renew_subscription, action: :renew)
      define(:change_subscription_plan, action: :change_plan, args: [:plan_id])
      define(:cancel_subscription, action: :cancel)
      define(:convert_subscription, action: :convert)

      define(:request_subscription_plan_change,
        action: :request_plan_change,
        args: [:subscription_id, :plan_id, :reason]
      )

      define(:request_subscription_cancel,
        action: :request_cancel,
        args: [:subscription_id, :reason]
      )

      define(:request_subscription_credit,
        action: :request_credit,
        args: [:subscription_id, :amount, :reason]
      )
    end

    resource Axonn.Billing.SubscriptionCharge do
      define(:open_subscription_charge, action: :open)
      define(:settle_subscription_charge, action: :settle)

      define(:subscription_charge_by_payment,
        action: :by_payment,
        args: [:provider, :ref],
        get?: true
      )
    end

    resource ProviderEvent do
      define(:receive_provider_event, action: :receive)
      define(:retry_provider_event, action: :retry)
    end

    resource Axonn.Billing.UsageReport do
      define(:record_usage_report, action: :record)
      define(:mark_usage_report_sent, action: :mark_sent)
    end

    resource Axonn.Billing.CreditPack do
      define(:seed_credit_pack, action: :seed)
      define(:list_credit_packs, action: :read)
      define(:update_credit_pack, action: :update)
    end

    resource Axonn.Billing.CreditPurchase do
      define(:open_credit_purchase, action: :open)
      define(:start_credit_purchase, action: :started)
      define(:mark_credit_purchase_paid, action: :mark_paid)

      define(:credit_purchase_by_payment,
        action: :by_payment,
        args: [:provider, :provider_ref],
        get?: true
      )
    end

    resource Axonn.Billing.CreditGrant do
      define(:grant_credits, action: :grant)
      define(:draw_credits, action: :draw, args: [:credits])
      define(:refund_credit_grant, action: :refund, args: [:reason])
    end

    resource Axonn.Billing.CreditDraw do
      define(:settle_credit_draw, action: :settle)
    end
  end

  @doc "The provider module, or `nil` when billing is off."
  @spec provider() :: module() | nil
  def provider do
    config = config()

    case Keyword.fetch(config, :provider) do
      {:ok, provider} -> provider
      :error -> if Keyword.has_key?(config, :secret_key), do: declared_payments()
    end
  end

  defp declared_payments, do: Axonn.Product.Declaration.identity().payments

  @doc "Whether the release bills: a payments provider, or a provider-owned subscription's provider."
  @spec enabled?() :: boolean()
  def enabled?, do: payments?() or provider() != nil

  @doc "The secret provider webhooks are signed with."
  @spec webhook_secret() :: Axonn.Billing.Secret.t() | nil
  def webhook_secret, do: Keyword.get(config(), :webhook_secret)

  @doc "The provider's API key."
  @spec secret_key() :: Axonn.Billing.Secret.t() | nil
  def secret_key, do: Keyword.get(config(), :secret_key)

  defp config, do: Axonn.Config.get_env(:axonn, __MODULE__, [])

  @doc "PubSub topic a tenant's billing screens listen on."
  @spec topic(Ash.UUID.t()) :: String.t()
  def topic(tenant_id), do: "billing:" <> to_string(tenant_id)

  @doc false
  def broadcast(tenant_id),
    do:
      Phoenix.PubSub.broadcast(
        Axonn.Platform.Config.pubsub(),
        topic(tenant_id),
        {:billing_changed, tenant_id}
      )

  @doc "Stores one verified provider event for `Axonn.Billing.Workers.ProcessEvent`."
  @spec store_event(String.t(), map()) :: {:ok, ProviderEvent.t()} | {:error, term()}
  def store_event(provider_key, event) do
    receive_provider_event(
      %{
        provider: provider_key,
        event_ref: event.ref,
        event_type: event.type,
        occurred_at: event.occurred_at,
        # Stored as the JSON it is read back as.
        payload: event |> Jason.encode!() |> Jason.decode!()
      },
      authorize?: false
    )
  end

  @doc """
  The tenant's customer at the configured provider, created there on first
  use.
  """
  @spec ensure_account(Axonn.Tenancy.Tenant.t(), keyword()) ::
          {:ok, BillingAccount.t()} | {:error, term()}
  def ensure_account(tenant, opts \\ []) do
    with {:ok, provider} <- configured() do
      case account_for(tenant.id) do
        {:ok, account} ->
          {:ok, account}

        {:error, :no_account} ->
          with {:ok, customer_ref} <- provider.create_customer(tenant) do
            record_billing_account(
              %{tenant_id: tenant.id, provider: provider.key(), customer_ref: customer_ref},
              Keyword.merge([tenant: tenant.id, authorize?: false], opts)
            )
          end
      end
    end
  end

  @doc "The tenant's customer at the configured provider, if it has one."
  @spec account_for(Ash.UUID.t()) :: {:ok, BillingAccount.t()} | {:error, :no_account | term()}
  def account_for(tenant_id) do
    with {:ok, provider} <- configured() do
      BillingAccount
      |> Ash.Query.filter(provider == ^provider.key())
      |> Ash.Query.set_tenant(tenant_id)
      |> Ash.read_one(authorize?: false)
      |> case do
        {:ok, nil} -> {:error, :no_account}
        other -> other
      end
    end
  end

  defp configured do
    case provider() do
      nil -> {:error, :billing_disabled}
      provider -> {:ok, provider}
    end
  end

  @doc """
  The provider's hosted checkout for `plan`: paying returns to `success_url`,
  leaving returns to `cancel_url`.

  An organization with a live subscription (`billing/FR-016`) is refused with
  `{:error, :already_subscribed}` before anything is created at the provider.
  The check and the provider call run under one lock per organization.
  """
  @spec checkout_url(Axonn.Tenancy.Tenant.t(), Plan.t(), String.t(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, term()}
  def checkout_url(tenant, plan, success_url, cancel_url, opts \\ [])
      when is_binary(success_url) and is_binary(cancel_url) do
    with {:ok, provider} <- configured() do
      Axonn.AdvisoryLock.with_lock(
        Subscription,
        {@checkout_lock_namespace, to_string(tenant.id)},
        fn ->
          with :ok <- ensure_unsubscribed(tenant.id),
               {:ok, account} <- ensure_account(tenant, opts),
               %{} = refs <- Map.get(plan.provider_refs, provider.key(), {:error, :no_price}) do
            provider.checkout_url(account.customer_ref, refs, success_url, cancel_url)
          end
        end
      )
    end
  end

  defp ensure_unsubscribed(tenant_id) do
    live? =
      Subscription
      |> Ash.Query.filter(status in ^@checkout_blocking_statuses)
      |> Ash.Query.set_tenant(tenant_id)
      |> Ash.exists?(authorize?: false)

    if live?, do: {:error, :already_subscribed}, else: :ok
  end

  @doc "The provider's customer portal, returning to `return_url`."
  @spec portal_url(Axonn.Tenancy.Tenant.t(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, term()}
  def portal_url(tenant, return_url, opts \\ []) do
    with {:ok, provider} <- configured(),
         {:ok, account} <- ensure_account(tenant, opts) do
      provider.portal_url(account.customer_ref, return_url)
    end
  end

  @doc """
  An operator's move of `subscription` to `plan`, audited with `reason`:
  charged and applied at once for a subscription the platform owns, asked
  of the provider for one it still owns.
  """
  def request_plan_change(subscription, plan, reason, opts),
    do: request_subscription_plan_change(subscription.id, plan.id, reason, opts)

  @doc "An operator's cancellation of `subscription` at its period end, audited with `reason`."
  def request_cancel(subscription, reason, opts),
    do: request_subscription_cancel(subscription.id, reason, opts)

  @doc "An operator's credit of `amount` in the minor unit to `subscription`'s customer."
  def request_credit(subscription, amount, reason, opts),
    do: request_subscription_credit(subscription.id, amount, reason, opts)

  @doc "The platform's own subscriptions (`billing/FR-003`): `Axonn.Billing.Subscriptions`."
  defdelegate checkout(tenant, plan, return_url, opts), to: Axonn.Billing.Subscriptions
  defdelegate confirm_checkouts(tenant_id), to: Axonn.Billing.Subscriptions
  defdelegate checkout_pending?(tenant_id), to: Axonn.Billing.Subscriptions, as: :pending?
  defdelegate notification(conn), to: Axonn.Billing.Subscriptions
  defdelegate pay_now(subscription, return_url, opts), to: Axonn.Billing.Subscriptions
  defdelegate change_plan(subscription, plan), to: Axonn.Billing.Subscriptions
  defdelegate cancel(subscription), to: Axonn.Billing.Subscriptions
  defdelegate owned?(subscription), to: Axonn.Billing.Subscriptions

  @doc "Credit packs (`billing/FR-022`): `Axonn.Billing.CreditPacks`."
  defdelegate seed_credit_packs(), to: Axonn.Billing.CreditPacks, as: :seed
  defdelegate offered_credit_packs(), to: Axonn.Billing.CreditPacks, as: :offered

  defdelegate buy_credit_pack(tenant_id, pack_key, return_url, opts),
    to: Axonn.Billing.CreditPacks,
    as: :buy

  defdelegate confirm_credit_purchase(purchase), to: Axonn.Billing.CreditPacks, as: :confirm
  defdelegate open_credit_purchases(tenant_id), to: Axonn.Billing.CreditPacks, as: :open_purchases
  defdelegate credit_balance(tenant_id), to: Axonn.Billing.CreditPacks, as: :balance

  @doc "Whether a payments provider takes this release's payments."
  @spec payments?() :: boolean()
  def payments?, do: not is_nil(Axonn.Billing.Payments.provider())

  @doc "Whether `source` is the payments provider's notification source."
  @spec payments_source?(String.t()) :: boolean()
  def payments_source?(source) do
    case Axonn.Billing.Payments.provider() do
      nil -> false
      provider -> provider.id() == source
    end
  end

  @doc "Where `tenant_id` stands in its period: `Axonn.Billing.PeriodStanding`."
  @spec period_standing(Ash.UUID.t()) ::
          {:ok, Axonn.Billing.PeriodStanding.t()} | {:error, term()}
  def period_standing(tenant_id), do: Axonn.Billing.PeriodStanding.of(tenant_id)

  @spec period_standing!(Ash.UUID.t()) :: Axonn.Billing.PeriodStanding.t()
  def period_standing!(tenant_id) do
    case period_standing(tenant_id) do
      {:ok, standing} -> standing
      {:error, reason} -> raise ArgumentError, "period standing unreadable: #{inspect(reason)}"
    end
  end

  @doc """
  The current billing period of each of `tenant_ids`, in one query: the live
  subscription's `[current_period_start, current_period_end)`, or the calendar
  month for a tenant without one (the period the usage section reports on).
  Keyed by tenant id.
  """
  @spec current_periods([Ash.UUID.t()]) :: %{Ash.UUID.t() => {DateTime.t(), DateTime.t()}}
  def current_periods([]), do: %{}

  def current_periods(tenant_ids) do
    live =
      Subscription
      |> Ash.Query.filter(
        tenant_id in ^tenant_ids and status in [:active, :past_due, :trialing] and
          not is_nil(current_period_start) and not is_nil(current_period_end)
      )
      |> Ash.Query.sort(provider_updated_at: :asc)
      |> Ash.Query.select([:tenant_id, :current_period_start, :current_period_end])
      |> Ash.read!(authorize?: false)
      # Bounded by the ids asked for (a page of tenants); sorted oldest first
      # so the newest live subscription of a tenant is the one `Map.new` keeps,
      # as `current_subscription/2` would pick it.
      |> Map.new(&{&1.tenant_id, {&1.current_period_start, &1.current_period_end}})

    month = calendar_month()
    Map.new(tenant_ids, &{&1, Map.get(live, &1, month)})
  end

  @doc "The calendar month now falls in, half-open."
  @spec calendar_month() :: {DateTime.t(), DateTime.t()}
  def calendar_month do
    now = DateTime.utc_now()
    start = %{now | day: 1, hour: 0, minute: 0, second: 0, microsecond: {0, 6}}
    {start, DateTime.shift(start, month: 1)}
  end

  @doc """
  The tenant's live subscription (active or past due), with its plan, or
  `nil`.
  """
  @spec current_subscription(Ash.UUID.t(), keyword()) :: Subscription.t() | nil
  def current_subscription(tenant_id, opts \\ [authorize?: false]) do
    Subscription
    |> Ash.Query.filter(status in [:active, :past_due, :trialing])
    |> Ash.Query.sort(provider_updated_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.Query.load(:plan)
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read_one!(opts)
  end

  @doc """
  The platform-funded tokens `tenant`'s plan includes per period: the live
  subscription's plan, else the price-list row of the tenant's own plan (an
  operator's override first), which is where an organization without a
  subscription (the free plan) finds its allowance. Nil when no row has one.
  """
  @spec included_tokens(map(), Subscription.t() | nil) :: non_neg_integer() | nil
  def included_tokens(_tenant, %{plan: %{included_tokens: tokens}}) when is_integer(tokens),
    do: tokens

  def included_tokens(tenant, _no_subscription) do
    plan = Map.get(tenant, :plan_override) || Map.get(tenant, :plan)

    case list_plans(
           authorize?: false,
           query: [filter: [key: plan], select: [:included_tokens], limit: 1]
         ) do
      {:ok, [%{included_tokens: tokens}]} -> tokens
      _none -> nil
    end
  end

  @doc """
  Writes every plan in `path` (default: `priv/billing/plans.yaml`), keyed on
  `key`. Running it twice leaves one row per plan, carrying the file's latest
  values; a plan the file gives no provider references keeps the stored
  ones. Returns the keys written, in file order.
  """
  @spec seed_plans(Path.t()) :: {:ok, [String.t()]} | {:error, term()}
  def seed_plans(path \\ Application.app_dir(:axonn_platform, "priv/billing/plans.yaml")) do
    with {:ok, %{"plans" => plans}} when is_list(plans) <- YamlElixir.read_from_file(path) do
      Ash.transact(Plan, fn ->
        Enum.reduce_while(plans, [], fn plan, keys ->
          case plan |> with_stored_refs() |> seed_plan(authorize?: false) do
            {:ok, seeded} -> {:cont, [seeded.key | keys]}
            {:error, error} -> {:halt, {:error, error}}
          end
        end)
      end)
      |> case do
        {:ok, keys} when is_list(keys) -> {:ok, Enum.reverse(keys)}
        {:error, error} -> {:error, error}
      end
    else
      {:ok, _other} -> {:error, "#{path} has no `plans` list"}
      {:error, error} -> {:error, error}
    end
  end

  defp with_stored_refs(%{"key" => key} = plan) when is_binary(key) do
    if Map.get(plan, "provider_refs") in [nil, %{}] do
      case list_plans!(authorize?: false, query: [filter: [key: key], select: [:provider_refs]]) do
        [%{provider_refs: refs}] -> Map.put(plan, "provider_refs", refs)
        [] -> Map.put(plan, "provider_refs", %{})
      end
    else
      plan
    end
  end

  defp with_stored_refs(plan), do: plan

  @doc """
  The sold paid plans a free tenant may upgrade to, cheapest first and the
  plans sold by contact last. A row whose key is not a sold plan (a retired
  one a subscription still names) is not offered, nor is a plan with prices
  but none in `opts[:currency]`, the release's currency by default
  (`billing/FR-020`).
  """
  @spec upgrade_plans(keyword()) :: [Plan.t()]
  def upgrade_plans(opts \\ []) do
    {currency, opts} = Keyword.pop_lazy(opts, :currency, &currency/0)
    sold = for key <- Axonn.Tenancy.Plans.keys(), key != :free, do: Atom.to_string(key)

    opts
    |> Keyword.put(:query, filter: [key: [in: sold]], sort: [key: :asc])
    |> list_plans!()
    |> Enum.filter(&offered?(&1, currency))
    |> Enum.sort_by(&{Plan.price(&1, currency) == nil, Plan.price(&1, currency)})
  end

  @doc "Whether `plan` is offered in `currency`: priced in it, or sold by contact."
  @spec offered?(Plan.t(), String.t() | atom()) :: boolean()
  def offered?(plan, currency), do: sold_by_contact?(plan) or Plan.price(plan, currency) != nil

  @doc """
  The price-list rows with prices but none in `currency`, which no tenant is
  offered and the operator's admin lists as unpriced (`billing/FR-020`).
  """
  @spec unpriced_plans(String.t() | atom()) :: [Plan.t()]
  def unpriced_plans(currency) do
    code = AxonnPayments.Money.normalize(currency)

    [authorize?: false, query: [sort: [key: :asc]]]
    |> list_plans!()
    |> Enum.filter(&(not sold_by_contact?(&1) and Plan.price(&1, code) == nil))
  end

  @doc "Whether `plan` carries no list price and is sold by contact (`billing/FR-009`)."
  @spec sold_by_contact?(Plan.t()) :: boolean()
  def sold_by_contact?(%Plan{prices: prices}), do: prices == %{}

  @doc "The currency the release sells in, from the product declaration: `\"USD\"`."
  @spec currency(map()) :: String.t()
  def currency(identity \\ Axonn.Product.Declaration.identity()),
    do: AxonnPayments.Money.normalize(identity.currency)

  @doc """
  `amount` minor units of `currency` as a person reads them, in the
  currency's own format and never converted: `$25`, `2 900 ₽`, `10.50 CHF`.
  """
  @spec format_price(non_neg_integer(), String.t() | atom()) :: String.t()
  def format_price(amount, currency) when is_integer(amount) do
    code = AxonnPayments.Money.normalize(currency)

    value =
      amount |> AxonnPayments.Money.to_decimal_string(code) |> String.replace(~r/\.0+\z/, "")

    case code do
      "USD" -> "$" <> value
      "EUR" -> "€" <> value
      "GBP" -> "£" <> value
      "RUB" -> group(value) <> " ₽"
      _other -> value <> " " <> code
    end
  end

  defp group(value) do
    [whole | fraction] = String.split(value, ".")

    grouped =
      whole
      |> String.reverse()
      |> String.graphemes()
      |> Enum.chunk_every(3)
      |> Enum.map_join(" ", &Enum.join/1)
      |> String.reverse()

    Enum.join([grouped | fraction], ",")
  end

  @doc """
  Where a buyer of a plan sold by contact is sent (`billing/FR-009`), a URL
  such as `mailto:`; `config :axonn, :sales_contact_url`, nil when unset.
  """
  @spec sales_contact() :: String.t() | nil
  def sales_contact, do: Axonn.Config.get_env(:axonn, :sales_contact_url)

  @doc """
  Reports every subscribed tenant's overage to the provider. Run hourly by
  `Axonn.Billing.Workers.ReportUsage`.
  """
  @spec report_usage() :: :ok
  def report_usage, do: Axonn.Billing.UsageReporter.run()
end
