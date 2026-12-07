defmodule Lagrange.Billing do
  @moduledoc """
  Plans, the tenant's subscription, credit packs and the period's standing.

  The platform owns the subscription (`billing/FR-003`) and the payments
  provider (`Lagrange.Billing.Payments`) only moves money. With no payments
  provider set up billing is off: the webhook route answers 404 and every
  tenant keeps its plan.
  """
  @moduledoc tier: :public
  use Lagrange.Domain,
    ash: [otp_app: :lagrange_platform],
    boundary: [check: [in: false, out: false]]

  require Ash.Query

  alias Lagrange.Billing.BillingAccount
  alias Lagrange.Billing.Plan
  alias Lagrange.Billing.Subscription

  resources do
    resource Plan do
      define(:seed_plan, action: :seed)
      define(:list_plans, action: :read)
      define(:get_plan, action: :read, get_by: [:id])
    end

    resource(BillingAccount)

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

    resource Lagrange.Billing.SubscriptionCharge do
      define(:open_subscription_charge, action: :open)
      define(:settle_subscription_charge, action: :settle)

      define(:subscription_charge_by_payment,
        action: :by_payment,
        args: [:provider, :ref],
        get?: true
      )
    end

    resource(Lagrange.Billing.ProviderEvent)

    resource Lagrange.Billing.OrderNumber do
      define(:take_order_number, action: :take)
      define(:renumber_order_number, action: :renumber)
      define(:current_order_number, action: :current, args: [:key])
    end

    resource(Lagrange.Billing.UsageReport)

    resource Lagrange.Billing.CreditPack do
      define(:seed_credit_pack, action: :seed)
      define(:list_credit_packs, action: :read)
      define(:update_credit_pack, action: :update)
    end

    resource Lagrange.Billing.CreditPurchase do
      define(:open_credit_purchase, action: :open)
      define(:start_credit_purchase, action: :started)
      define(:mark_credit_purchase_paid, action: :mark_paid)

      define(:credit_purchase_by_payment,
        action: :by_payment,
        args: [:provider, :provider_ref],
        get?: true
      )
    end

    resource Lagrange.Billing.CreditGrant do
      define(:grant_credits, action: :grant)
      define(:draw_credits, action: :draw, args: [:credits])
      define(:give_back_credits, action: :give_back, args: [:credits])
      define(:refund_credit_grant, action: :refund, args: [:reason])
      define(:take_back_credits, action: :take_back, args: [:reason])
    end

    resource Lagrange.Billing.CreditDraw do
      define(:settle_credit_draw, action: :settle)
    end

    resource Lagrange.Billing.CreditReservation do
      define(:hold_credits, action: :hold)
      define(:settle_credit_reservation, action: :settle)
      define(:close_credit_reservation, action: :close)
    end
  end

  @doc "Whether the release bills: a payments provider takes its payments."
  @spec enabled?() :: boolean()
  def enabled?, do: payments?()

  @doc "The Stripe API key `Lagrange.Billing.Conversion` reads provider-owned subscriptions with."
  @spec secret_key() :: Lagrange.Billing.Secret.t() | nil
  def secret_key, do: Keyword.get(config(), :secret_key)

  defp config, do: Lagrange.Config.moved_env(:lagrange_billing, __MODULE__, [])

  @doc "PubSub topic a tenant's billing screens listen on."
  @spec topic(Ash.UUID.t()) :: String.t()
  def topic(tenant_id), do: "billing:" <> to_string(tenant_id)

  @doc false
  def broadcast(tenant_id),
    do:
      Phoenix.PubSub.broadcast(
        Lagrange.Platform.Config.pubsub(),
        topic(tenant_id),
        {:billing_changed, tenant_id}
      )

  @doc "The platform's own subscriptions (`billing/FR-003`): `Lagrange.Billing.Subscriptions`."
  defdelegate checkout(tenant, plan, return_url, opts), to: Lagrange.Billing.Subscriptions
  defdelegate confirm_checkouts(tenant_id), to: Lagrange.Billing.Subscriptions
  defdelegate checkout_pending?(tenant_id), to: Lagrange.Billing.Subscriptions, as: :pending?
  defdelegate notification(conn), to: Lagrange.Billing.Subscriptions
  defdelegate pay_now(subscription, return_url, opts), to: Lagrange.Billing.Subscriptions

  defdelegate change_plan(subscription, plan, now \\ DateTime.utc_now(), opts \\ []),
    to: Lagrange.Billing.Subscriptions

  defdelegate upgrade_amount(subscription, plan, now), to: Lagrange.Billing.Subscriptions
  defdelegate cancel(subscription), to: Lagrange.Billing.Subscriptions
  defdelegate owned?(subscription), to: Lagrange.Billing.Subscriptions
  defdelegate prepaid?(subscription), to: Lagrange.Billing.Subscriptions
  defdelegate open_renewal(subscription), to: Lagrange.Billing.Subscriptions
  defdelegate next_plan(subscription), to: Lagrange.Billing.Subscriptions
  defdelegate payments_provider(), to: Lagrange.Billing.Payments, as: :provider
  defdelegate payments_providers(), to: Lagrange.Billing.Payments, as: :offered

  @doc "Credit packs (`billing/FR-022`): `Lagrange.Billing.CreditPacks`."
  defdelegate seed_credit_packs(), to: Lagrange.Billing.CreditPacks, as: :seed
  defdelegate offered_credit_packs(), to: Lagrange.Billing.CreditPacks, as: :offered

  defdelegate buy_credit_pack(tenant_id, pack_key, return_url, opts),
    to: Lagrange.Billing.CreditPacks,
    as: :buy

  defdelegate confirm_credit_purchase(purchase), to: Lagrange.Billing.CreditPacks, as: :confirm

  defdelegate open_credit_purchases(tenant_id),
    to: Lagrange.Billing.CreditPacks,
    as: :open_purchases

  defdelegate credit_balance(tenant_id), to: Lagrange.Billing.CreditPacks, as: :balance

  @doc "`tenant_id`'s unexpired, unrefunded credit grants, soonest-expiring first."
  defdelegate spendable_credits(tenant_id), to: Lagrange.Billing.CreditPacks, as: :spendable

  @doc "Whether a payments provider takes this release's payments."
  @spec payments?() :: boolean()
  def payments?, do: not is_nil(Lagrange.Billing.Payments.provider())

  @doc "Whether `source` is the payments provider's notification source."
  @spec payments_source?(String.t()) :: boolean()
  def payments_source?(source), do: Lagrange.Billing.Payments.offered_provider(source) != nil

  @doc "Where `tenant_id` stands in its period: `Lagrange.Billing.PeriodStanding`."
  @spec period_standing(Ash.UUID.t()) ::
          {:ok, Lagrange.Billing.PeriodStanding.t()} | {:error, term()}
  def period_standing(tenant_id), do: Lagrange.Billing.PeriodStanding.of(tenant_id)

  @spec period_standing!(Ash.UUID.t()) :: Lagrange.Billing.PeriodStanding.t()
  def period_standing!(tenant_id) do
    case period_standing(tenant_id) do
      {:ok, standing} -> standing
      {:error, reason} -> raise ArgumentError, "period standing unreadable: #{inspect(reason)}"
    end
  end

  @doc """
  The current billing period of each of `tenant_ids`, in one query: the live
  subscription's `[current_period_start, current_period_end)` while the
  release bills and that period has not ended, or else the calendar month
  (the period the usage section reports on). Keyed by tenant id.
  """
  @spec current_periods([Ash.UUID.t()]) :: %{Ash.UUID.t() => {DateTime.t(), DateTime.t()}}
  def current_periods([]), do: %{}

  def current_periods(tenant_ids) do
    live = if enabled?(), do: subscription_periods(tenant_ids), else: %{}
    month = calendar_month()
    Map.new(tenant_ids, &{&1, Map.get(live, &1, month)})
  end

  defp subscription_periods(tenant_ids) do
    now = DateTime.utc_now()

    Subscription
    |> Ash.Query.filter(
      tenant_id in ^tenant_ids and status in [:active, :past_due, :trialing] and
        not is_nil(current_period_start) and current_period_end > ^now
    )
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.Query.select([:tenant_id, :current_period_start, :current_period_end])
    |> Ash.read!(authorize?: false)
    # ⚠️ Bounded by the ids asked for (a page of tenants); sorted oldest first
    # so the newest live subscription of a tenant is the one `Map.new` keeps,
    # as `current_subscription/2` would pick it.
    |> Map.new(&{&1.tenant_id, {&1.current_period_start, &1.current_period_end}})
  end

  @doc "The calendar month now falls in, half-open."
  @spec calendar_month() :: {DateTime.t(), DateTime.t()}
  defdelegate calendar_month, to: Lagrange.Metering

  @doc "The tenant's subscription charge `id`, or `{:error, _}` when it has none by that id."
  @spec get_charge(Ash.UUID.t(), Ash.UUID.t()) ::
          {:ok, Lagrange.Billing.SubscriptionCharge.t()} | {:error, term()}
  def get_charge(tenant_id, id),
    do: Ash.get(Lagrange.Billing.SubscriptionCharge, id, tenant: tenant_id, authorize?: false)

  @doc """
  The tenant's live subscription (active or past due), with its plan, or
  `nil`.
  """
  @spec current_subscription(Ash.UUID.t(), keyword()) :: Subscription.t() | nil
  def current_subscription(tenant_id, opts \\ [authorize?: false]) do
    Subscription
    |> Ash.Query.filter(status in [:active, :past_due, :trialing])
    |> Ash.Query.sort(inserted_at: :desc)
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
  The boot check for `metering/FR-036`: a paid plan with no price-list row has
  no included credits, so its tenants stop at their balance.
  """
  @spec unlisted_paid_plans_check() :: :ok | {:warn, String.t()}
  def unlisted_paid_plans_check do
    case list_plans(Lagrange.Billing.CreditPacks.system(query: [select: [:key]])) do
      {:ok, rows} ->
        listed = MapSet.new(rows, & &1.key)

        case Enum.reject(Lagrange.Tenancy.Plans.keys(), fn key ->
               not Lagrange.Tenancy.Plans.paid?(key) or MapSet.member?(listed, to_string(key))
             end) do
          [] ->
            :ok

          unlisted ->
            {:warn,
             "paid plans #{Enum.map_join(unlisted, ", ", &to_string/1)} have no price-list row: " <>
               "their included credits read as zero and their tenants stop at their balance."}
        end

      _unreadable ->
        :ok
    end
  rescue
    _repo_not_started -> :ok
  end

  @doc "How many days credits returned to an expired grant stay spendable (`billing/FR-033`)."
  @spec returned_credit_days() :: pos_integer()
  def returned_credit_days, do: Keyword.get(config(), :returned_credit_days, 30)

  @doc "Whether `tenant`'s plan has a price-list row: the live subscription's plan, or the row its plan names."
  @spec plan_listed?(map(), Subscription.t() | nil) :: boolean()
  def plan_listed?(_tenant, %{plan: %Plan{}}), do: true

  def plan_listed?(tenant, _no_subscription) do
    plan = Map.get(tenant, :plan_override) || Map.get(tenant, :plan)

    case list_plans(
           Lagrange.Billing.CreditPacks.system(
             query: [filter: [key: plan], select: [:id], limit: 1]
           )
         ) do
      {:ok, [_row]} -> true
      _none -> false
    end
  end

  @doc """
  Writes every plan in `path`, keyed on `key`. With no `path` it reads
  `config :lagrange_billing, :plans_path`, a path or `{app, relative_path}`, and
  returns an error naming that key when it is unset: no price list ships as a
  default. `priv/billing/plans.sample.yaml` is a starting point. Running it twice leaves one row per plan, carrying the file's latest
  values; a plan the file gives no provider references keeps the stored
  ones. Returns the keys written, in file order, or
  `{:error, {:extension_not_registered, Lagrange.Billing.Extension}}` and
  writes nothing when the product does not register billing.
  """
  @spec seed_plans(Path.t() | nil) :: {:ok, [String.t()]} | {:error, term()}
  def seed_plans(path \\ nil) do
    with :ok <- registered(),
         {:ok, path} <- plans_path(path),
         {:ok, plans} <- read_plans(path) do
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
    end
  end

  defp plans_path(path) when is_binary(path), do: {:ok, path}

  defp plans_path(nil) do
    case Lagrange.Config.get_env(:lagrange_billing, :plans_path) do
      {app, relative} ->
        {:ok, Application.app_dir(app, relative)}

      path when is_binary(path) ->
        {:ok, path}

      nil ->
        {:error,
         "no price list: pass a path, or set `config :lagrange_billing, :plans_path, " <>
           "{:my_app, \"priv/billing/plans.yaml\"}` (lagrange_billing's " <>
           "priv/billing/plans.sample.yaml is a starting point)"}
    end
  end

  defp read_plans(path) do
    case YamlElixir.read_from_file(path) do
      {:ok, %{"plans" => plans}} when is_list(plans) -> {:ok, plans}
      {:ok, _other} -> {:error, "#{path} has no `plans` list"}
      {:error, error} -> {:error, error}
    end
  end

  defp registered do
    product = Lagrange.Config.get_env(:lagrange_kernel, :product)

    with true <- is_atom(product) and product != nil and Code.ensure_loaded?(product),
         true <- Spark.Dsl.is?(product, Lagrange.Product),
         extensions when is_list(extensions) <- Lagrange.Product.Info.extensions(product),
         false <- Enum.any?(extensions, &(&1.module == Lagrange.Billing.Extension)) do
      {:error, {:extension_not_registered, Lagrange.Billing.Extension}}
    else
      _registered_or_default -> :ok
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
    sold = for key <- Lagrange.Tenancy.Plans.keys(), key != :free, do: Atom.to_string(key)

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
    code = PaymentProviders.Money.normalize(currency)

    [authorize?: false, query: [sort: [key: :asc]]]
    |> list_plans!()
    |> Enum.filter(&(not sold_by_contact?(&1) and Plan.price(&1, code) == nil))
  end

  @doc "Whether `plan` carries no list price and is sold by contact (`billing/FR-009`)."
  @spec sold_by_contact?(Plan.t()) :: boolean()
  def sold_by_contact?(%Plan{prices: prices}), do: prices == %{}

  @doc "The currency the release sells in, from the product declaration: `\"USD\"`."
  @spec currency(map()) :: String.t()
  def currency(identity \\ Lagrange.Product.Declaration.identity()),
    do: PaymentProviders.Money.normalize(identity.currency)

  @doc """
  `amount` minor units of `currency` as a person reads them, in the
  currency's own format and never converted: `$25`, `2 900 ₽`, `7 300 ֏`,
  `10.50 CHF`.
  """
  @spec format_price(non_neg_integer(), String.t() | atom()) :: String.t()
  def format_price(amount, currency) when is_integer(amount) do
    code = PaymentProviders.Money.normalize(currency)

    value =
      amount |> PaymentProviders.Money.to_decimal_string(code) |> String.replace(~r/\.0+\z/, "")

    case code do
      "USD" -> "$" <> value
      "EUR" -> "€" <> value
      "GBP" -> "£" <> value
      "RUB" -> group(value) <> " ₽"
      "AMD" -> group(value) <> " ֏"
      _other -> value <> " " <> code
    end
  end

  @doc """
  What a charge or purchase took, listed amount first when it was converted
  (`billing/FR-020`): `$20 · 7 300 ֏`, or `7 300 ֏` alone.
  """
  @spec format_charge(%{
          amount: non_neg_integer(),
          currency: String.t(),
          list_amount: non_neg_integer() | nil,
          list_currency: String.t() | nil
        }) :: String.t()
  def format_charge(%{list_amount: list, list_currency: list_currency} = charge)
      when is_integer(list) and is_binary(list_currency),
      do:
        format_price(list, list_currency) <> " · " <> format_price(charge.amount, charge.currency)

  def format_charge(charge), do: format_price(charge.amount, charge.currency)

  @doc """
  `amount` of the release's `currency` as `provider` (the default one when
  nil) charges it: `$20 · 7 300 ֏` when it converts, `$20` when it does not
  (`billing/FR-020`).
  """
  @spec format_offer(non_neg_integer(), String.t(), module() | nil) :: String.t()
  def format_offer(amount, currency \\ currency(), provider \\ nil) do
    with provider when not is_nil(provider) <- provider || Lagrange.Billing.Payments.provider(),
         {:ok, charged} <- Lagrange.Billing.Payments.price(provider, amount, currency) do
      format_charge(charged)
    else
      _none -> format_price(amount, currency)
    end
  end

  @typedoc "One row of an organization's payment history."
  @type payment :: %{
          at: DateTime.t(),
          item: {:plan, String.t()} | {:credits, pos_integer()},
          amount: String.t(),
          provider: String.t() | nil,
          state: :paid | :requires_action,
          test: boolean(),
          pay_url: String.t() | nil
        }

  @doc """
  `tenant_id`'s payments, newest first (`billing/FR-031`): the paid
  subscription charges and credit packs, and the period waiting on the
  tenant with its pay link.
  """
  @spec payments(Ash.UUID.t()) :: [payment()]
  def payments(tenant_id) do
    plans = Plan |> Ash.read!(authorize?: false) |> Map.new(&{&1.id, &1.key})

    charges =
      Lagrange.Billing.SubscriptionCharge
      |> Ash.Query.filter(state in [:paid, :requires_action] and amount > 0)
      |> Ash.Query.set_tenant(tenant_id)
      |> Ash.read!(authorize?: false)
      |> Enum.map(fn charge ->
        payment(charge, charge, {:plan, plans[charge.plan_id]}, charge.state, charge.action_url)
      end)

    packs =
      Lagrange.Billing.CreditPurchase
      |> Ash.Query.filter(state == :paid)
      |> Ash.Query.set_tenant(tenant_id)
      |> Ash.read!(authorize?: false)
      |> Enum.map(fn purchase ->
        priced = Map.put(purchase, :amount, purchase.total_cents)
        payment(purchase, priced, {:credits, purchase.credits}, :paid, nil)
      end)

    Enum.sort_by(charges ++ packs, & &1.at, {:desc, DateTime})
  end

  defp payment(record, priced, item, state, pay_url) do
    %{
      at: record.paid_at || record.inserted_at,
      item: item,
      amount: format_charge(priced),
      provider: provider_name(record.provider),
      state: state,
      test: record.test,
      pay_url: pay_url
    }
  end

  defp provider_name(nil), do: nil

  defp provider_name(id) do
    case Lagrange.Billing.Payments.resolve(id, []) do
      {:ok, provider} -> provider.name()
      :none -> id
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
  such as `mailto:`; `config :lagrange_billing, :sales_contact_url`, nil when unset.
  """
  @spec sales_contact() :: String.t() | nil
  def sales_contact, do: Lagrange.Config.moved_env(:lagrange_billing, :sales_contact_url)

  @doc "The Oban crontab of this context's sweeps."
  @spec crontab() :: [{String.t(), module()}]
  def crontab do
    [
      {"13 * * * *", Lagrange.Billing.Workers.RenewalSweep},
      {"*/10 * * * *", Lagrange.Billing.Workers.ReleaseCreditHolds}
    ]
  end
end
