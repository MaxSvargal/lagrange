defmodule Lagrange.Billing.Payments do
  @moduledoc """
  Platform billing's payments through `LagrangePayments.Provider`
  (`billing/FR-001`): a hosted checkout that saves a payment method, a
  charge of a saved method, a payment read, a refund and the provider's
  notification. Amounts are minor units; nothing here marks anything paid
  except through `LagrangePayments.Notification`, from the fetched payment.

  The provider is `config :lagrange_billing, Lagrange.Billing.Payments, provider:` when
  set, else the product declaration's `payments` when it is a payments
  provider, else the first one the package offers in the release's currency.
  """
  @moduledoc tier: :internal

  alias LagrangePayments.Provider

  @doc "The release's payments provider, or nil when none is set up: the first `offered/0`."
  @spec provider() :: module() | nil
  def provider do
    case Keyword.fetch(Lagrange.Config.moved_env(:lagrange_billing, __MODULE__, []), :provider) do
      {:ok, provider} -> provider
      :error -> List.first(offered())
    end
  end

  @doc """
  The providers a checkout offers, in order (`billing/FR-030`): each one
  configured that takes the running product's currency or has a rate for it, its
  declared provider first. `config :lagrange_billing, Lagrange.Billing.Payments,
  providers:` or `provider:` sets the list outright.
  """
  @spec offered() :: [module()]
  def offered do
    config = Lagrange.Config.moved_env(:lagrange_billing, __MODULE__, [])

    cond do
      Keyword.has_key?(config, :providers) ->
        config[:providers]

      Keyword.has_key?(config, :provider) ->
        List.wrap(config[:provider])

      true ->
        identity = %{currency: Lagrange.Config.product_fact([:identity], :currency)}
        currency = Lagrange.Billing.currency(identity)
        payments = Lagrange.Config.product_fact([:billing], :payments)

        declared =
          if payments_provider?(payments) and payments.configured?(),
            do: [payments],
            else: []

        case Enum.filter(Enum.uniq(declared ++ Provider.listed()), &sold?(&1, currency)) do
          [] -> Provider.offered(currency)
          offered -> offered
        end
    end
  end

  defp sold?(provider, currency), do: provider.configured?() and sells?(provider, currency)

  @doc "The offered provider whose id is `id`, or nil once it is no longer configured."
  @spec offered_provider(String.t() | nil) :: module() | nil
  def offered_provider(id), do: Enum.find(offered(), &(&1.id() == id))

  @type fallback :: :default | :listed

  @doc """
  The provider for `id`: the offered one with that id, else the first
  fallback that answers, in order. `:default` is `provider/0`, the release's
  provider. `:listed` is `LagrangePayments.Provider.fetch/1`, a listed
  provider even when it is not configured. A nil or empty id skips the
  offered lookup.
  """
  @spec resolve(String.t() | atom() | nil, [fallback()]) :: {:ok, module()} | :none
  def resolve(id, fallbacks) do
    id = if is_nil(id), do: "", else: to_string(id)
    offered = if id == "", do: nil, else: offered_provider(id)

    case offered || Enum.find_value(fallbacks, &fallback(&1, id)) do
      nil -> :none
      provider -> {:ok, provider}
    end
  end

  defp fallback(:default, _id), do: provider()

  defp fallback(:listed, id) do
    case Provider.fetch(id) do
      {:ok, provider} -> provider
      :error -> nil
    end
  end

  @doc "Whether `provider` takes `currency`, or a currency the operator has a rate to (`billing/FR-020`)."
  @spec sells?(module(), String.t()) :: boolean()
  def sells?(provider, currency), do: match?({:ok, _price}, price(provider, 0, currency))

  @doc """
  `amount` minor units of the listed `currency` as `provider` charges them:
  unchanged when it takes `currency`, else converted at the operator's rate
  into the first currency it takes that has one, with the listed amount,
  its currency and the rate kept beside it (`billing/FR-020`).
  """
  @spec price(module(), non_neg_integer(), String.t()) ::
          {:ok,
           %{
             amount: non_neg_integer(),
             currency: String.t(),
             list_amount: non_neg_integer() | nil,
             list_currency: String.t() | nil,
             rate: Decimal.t() | nil
           }}
          | {:error, :no_rate}
  def price(provider, amount, currency) do
    currency = LagrangePayments.Money.normalize(currency)

    if Provider.takes?(provider, currency) do
      {:ok,
       %{amount: amount, currency: currency, list_amount: nil, list_currency: nil, rate: nil}}
    else
      rates = Lagrange.Billing.Rates.all()

      Enum.find_value(provider.currencies(), {:error, :no_rate}, fn to ->
        case Lagrange.Billing.Rates.convert(amount, currency, to, rates) do
          {:ok, charged, rate} ->
            {:ok,
             %{
               amount: charged,
               currency: to,
               list_amount: amount,
               list_currency: currency,
               rate: rate
             }}

          :no_rate ->
            nil
        end
      end)
    end
  end

  defp payments_provider?(module) when is_atom(module) and not is_nil(module) do
    Code.ensure_loaded?(module) and
      Provider in List.flatten(Keyword.get_values(module.module_info(:attributes), :behaviour))
  end

  defp payments_provider?(_module), do: false

  @doc """
  Starts the provider's hosted checkout for `order`
  (`t:LagrangePayments.Provider.order/0`), returning to `return_url`. With
  `save_method: true` (the default) the payment saves a method later charges
  use; a provider that cannot save one is refused with `:not_recurring`.
  """
  @spec checkout(map(), String.t(), keyword()) ::
          {:ok, %{ref: String.t(), redirect: String.t()}} | {:error, term()}
  def checkout(order, return_url, opts \\ []) do
    save? = Keyword.get(opts, :save_method, true)

    with {:ok, provider} <- configured(opts) do
      cond do
        save? and Provider.recurring?(provider) ->
          provider.start(order, return_url, Provider.key(order), save_method: true)

        save? ->
          {:error, :not_recurring}

        true ->
          provider.start(order, return_url, Provider.key(order))
      end
    end
  end

  @doc "Charges saved `method` off-session under idempotency key `key`."
  @spec charge(String.t(), Provider.charge(), String.t(), keyword()) ::
          {:ok, String.t()}
          | {:requires_action, String.t() | nil, String.t() | nil}
          | {:declined, String.t()}
          | {:error, term()}
  def charge(method, charge, key, opts \\ []) do
    with {:ok, provider} <- configured(opts) do
      if Provider.recurring?(provider),
        do: provider.charge(method, charge, key),
        else: {:error, :not_recurring}
    end
  end

  @doc "The payment `ref` as the provider reports it."
  @spec payment(String.t(), keyword()) :: {:ok, Provider.payment()} | {:error, term()}
  def payment(ref, opts \\ []) do
    with {:ok, provider} <- configured(opts), do: provider.payment(ref)
  end

  @doc "Refunds `money` of payment `ref` under idempotency key `key`."
  @spec refund(String.t(), Provider.money(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, term()}
  def refund(ref, money, key, opts \\ []) do
    with {:ok, provider} <- configured(opts), do: provider.refund(ref, money, key)
  end

  @doc """
  Handles the provider's notification request through
  `LagrangePayments.Notification.handle/3`: `{status, outcome}`.
  """
  @spec notification(Plug.Conn.t(), LagrangePayments.Notification.orders(), keyword()) ::
          {Plug.Conn.status(), term()}
  def notification(conn, orders, opts \\ []) do
    case configured(opts) do
      {:ok, provider} -> LagrangePayments.Notification.handle(provider, conn, orders)
      {:error, :payments_disabled} -> {404, {:error, :payments_disabled}}
    end
  end

  @doc "Fetches payment `ref` and marks its order paid when it succeeded for the order's amount."
  @spec confirm(String.t(), LagrangePayments.Notification.orders(), keyword()) ::
          {:ok, LagrangePayments.Notification.outcome()} | {:error, term()}
  def confirm(ref, orders, opts \\ []) do
    with {:ok, provider} <- configured(opts),
         do: LagrangePayments.Notification.confirm(provider, ref, orders)
  end

  defp configured(opts) do
    case Keyword.get_lazy(opts, :provider, fn -> provider() end) do
      nil -> {:error, :payments_disabled}
      provider -> {:ok, provider}
    end
  end
end
