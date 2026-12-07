defmodule PaymentProviders.Provider do
  @moduledoc """
  The interface every payment provider shares, and which
  providers a checkout offers.

  An order handed to a provider is a map with `id`, `attempt`, `currency`,
  `total_cents`, `lines` (`name`, `unit_cents`, `quantity`) and, when the
  visitor gave one, `email`. Amounts are minor units. A provider never marks
  anything paid: `PaymentProviders.Notification` does, from `payment/1`.

  Which providers exist is `config :payment_providers, :providers`, a list or
  a comma list of ids (`PAYMENT_PROVIDERS`), Stripe, YooKassa, AmeriaBank then
  Tochka when unset. A provider is offered when its secrets are set and it takes the
  order's currency. The fake provider is offered only when no real one is
  and `config :payment_providers, :fake` is true.

  Each provider function also takes a trailing `opts` keyword, read before
  the application's environment: `config/1` turns one account's
  credentials and settings into such options, which replace the
  application's values for that provider whole, and `on_exchange:`, a
  one-argument function, is handed each HTTP exchange. `apply_with/4` calls a
  provider function with them.
  """
  @moduledoc tier: :extension

  @type order :: %{
          required(:id) => String.t(),
          required(:currency) => String.t(),
          required(:total_cents) => non_neg_integer(),
          required(:lines) => [map()],
          optional(:attempt) => pos_integer(),
          optional(:email) => String.t() | nil
        }
  @type status :: :pending | :waiting_for_capture | :succeeded | :canceled
  @type payment :: %{
          required(:status) => status(),
          required(:amount) => integer() | nil,
          required(:currency) => String.t() | nil,
          optional(:order_id) => String.t() | nil,
          optional(:method) => String.t() | nil,
          optional(:reason) => String.t() | nil
        }
  @type money :: %{amount: pos_integer(), currency: String.t()}
  @type charge :: %{
          required(:amount) => pos_integer(),
          required(:currency) => String.t(),
          required(:description) => String.t(),
          optional(:reference) => String.t(),
          optional(:email) => String.t() | nil,
          optional(:return_url) => String.t() | nil
        }

  @callback id() :: String.t()
  @callback name() :: String.t()
  @callback configured?() :: boolean()
  @callback mode() :: :test | :live
  @callback currencies() :: [String.t()] | :any
  @callback start(order(), return_url :: String.t(), key :: String.t()) ::
              {:ok, %{ref: String.t(), redirect: String.t()}} | {:error, term()}
  @callback notification(
              raw_body :: binary(),
              headers :: [{String.t(), String.t()}],
              :inet.ip_address()
            ) ::
              {:ok, String.t()} | :ignore | {:error, :unverified}
  @callback refused_status() :: 200 | 400
  @callback payment(ref :: String.t()) :: {:ok, payment()} | {:error, term()}
  @callback refund(ref :: String.t(), money(), key :: String.t()) ::
              {:ok, String.t()} | {:error, term()}
  @callback refund_status(refund_ref :: String.t()) ::
              {:ok, :pending | :succeeded | :canceled} | {:error, term()}
  @callback secrets() :: [String.t()]
  @callback hosts() :: [String.t()]
  @callback start(order(), return_url :: String.t(), key :: String.t(), [
              {:save_method, boolean()}
            ]) ::
              {:ok, %{ref: String.t(), redirect: String.t()}} | {:error, term()}
  @callback charge(method :: String.t(), charge(), key :: String.t()) ::
              {:ok, String.t()}
              | {:requires_action, String.t() | nil, String.t() | nil}
              | {:declined, String.t()}
              | {:error, term()}

  @callback recurring?() :: boolean()
  @callback notifies?() :: boolean()
  @doc "The credential fields an account of this provider holds."
  @callback credential_fields() :: [atom()]
  @doc """
  The options that hold one account's `credentials` and settings for a call,
  no credential among them taken from the application's environment.
  """
  @callback config(credentials :: map()) :: keyword()
  @doc "The per-account settings `config/1` reads, as an options schema."
  @callback settings_schema() :: keyword()

  @optional_callbacks start: 4,
                      charge: 3,
                      recurring?: 0,
                      notifies?: 0,
                      credential_fields: 0,
                      config: 1,
                      settings_schema: 0

  @doc """
  Calls `provider`'s `function` with `args` and `opts` as its trailing
  options, merged into `start`'s own; a function without that arity is
  called with `args` alone.
  """
  @spec apply_with(module(), atom(), [term()], keyword()) :: term()
  def apply_with(provider, :start, [order, return_url, key | rest], opts),
    do: provider.start(order, return_url, key, Keyword.merge(List.first(rest, []), opts))

  def apply_with(provider, function, args, opts) do
    if Code.ensure_loaded?(provider) and function_exported?(provider, function, length(args) + 1),
      do: apply(provider, function, args ++ [opts]),
      else: apply(provider, function, args)
  end

  @doc """
  What `provider` can do: `:one_time` always, `:recurring` as `recurring?/1`
  answers, `:refund`, and `:receipt` when it sends receipts.
  """
  @spec features(module()) :: [atom()]
  def features(provider) do
    [:one_time] ++
      if(recurring?(provider), do: [:recurring], else: []) ++
      [:refund] ++
      if(asks_email?([provider]), do: [:receipt], else: [])
  end

  @doc """
  Whether `provider` saves a payment method at a first payment and charges
  it later (design D2): `start/4` and `charge/3`, unless its `recurring?/0`
  says the merchant cannot.
  """
  @spec recurring?(module()) :: boolean()
  def recurring?(provider) do
    Code.ensure_loaded?(provider) and function_exported?(provider, :charge, 3) and
      function_exported?(provider, :start, 4) and
      (not function_exported?(provider, :recurring?, 0) or provider.recurring?())
  end

  @doc """
  Whether `provider` sends a notification when a payment settles. One that
  does not (its `notifies?/0` says so) is known paid only by asking it, so
  a payment it reports started may already be paid.
  """
  @spec notifies?(module()) :: boolean()
  def notifies?(provider) do
    not (Code.ensure_loaded?(provider) and function_exported?(provider, :notifies?, 0) and
           not provider.notifies?())
  end

  @doc "The providers a subscription in `currency` offers: those `offered/2` names that recur."
  @spec recurring(String.t(), keyword()) :: [module()]
  def recurring(currency, opts \\ []), do: Enum.filter(offered(currency, opts), &recurring?/1)

  @real [
    PaymentProviders.Providers.Stripe,
    PaymentProviders.Providers.YooKassa,
    PaymentProviders.Providers.AmeriaBank,
    PaymentProviders.Providers.Tochka
  ]
  @fakes [PaymentProviders.Providers.Fake]

  @doc "Every provider the package has."
  @spec all() :: [module()]
  def all, do: @real ++ @fakes

  @doc "The provider whose id is `id`."
  @spec fetch(String.t() | nil) :: {:ok, module()} | :error
  def fetch(id) when is_binary(id) do
    case Enum.find(all(), &(&1.id() == id)) do
      nil -> :error
      provider -> {:ok, provider}
    end
  end

  def fetch(_id), do: :error

  @doc "The real providers, in the order of the `:providers` option or config."
  @spec listed(keyword()) :: [module()]
  def listed(opts \\ []) do
    case PaymentProviders.Config.get(opts, :providers) do
      ids when is_binary(ids) and ids != "" -> ids |> String.split(",") |> named()
      [_ | _] = ids -> ids |> Enum.map(&to_string/1) |> named()
      _unset -> @real
    end
  end

  defp named(ids) do
    ids
    |> Enum.map(&(&1 |> String.trim() |> String.downcase()))
    |> Enum.uniq()
    |> Enum.flat_map(fn id ->
      case Enum.find(@real, &(&1.id() == id)) do
        nil -> []
        provider -> [provider]
      end
    end)
  end

  @doc "The providers a checkout in `currency` offers, in order."
  @spec offered(String.t(), keyword()) :: [module()]
  def offered(currency, opts \\ []) do
    listed = listed(opts)

    case Enum.filter(listed, &(&1.configured?() and takes?(&1, currency))) do
      [] ->
        if Enum.all?(listed, &(not &1.configured?())),
          do: Enum.filter(@fakes, & &1.configured?()),
          else: []

      offered ->
        offered
    end
  end

  @doc "Whether `provider` takes payments in `currency`."
  @spec takes?(module(), String.t()) :: boolean()
  def takes?(provider, currency) do
    case provider.currencies() do
      :any -> true
      currencies -> PaymentProviders.Money.normalize(currency) in currencies
    end
  end

  @doc "Whether one of `providers` sends a receipt, so the checkout asks for the buyer's email."
  @spec asks_email?([module()]) :: boolean()
  def asks_email?(providers) do
    Enum.any?(providers, fn provider ->
      Code.ensure_loaded?(provider) and function_exported?(provider, :receipts?, 0) and
        provider.receipts?()
    end)
  end

  @doc """
  Whether a checkout in `currency` takes payment: `:not_set_up` when no
  provider is offered, `:test` when every offered one is in test mode,
  `:live` otherwise.
  """
  @spec mode(String.t(), keyword()) :: :not_set_up | :test | :live
  def mode(currency, opts \\ []) do
    case offered(currency, opts) do
      [] -> :not_set_up
      offered -> if Enum.all?(offered, &(&1.mode() == :test)), do: :test, else: :live
    end
  end

  @doc "The idempotency key of an order's payment attempt (design D4)."
  @spec key(%{id: String.t()}) :: String.t()
  def key(%{id: id} = order), do: "order-#{id}-#{Map.get(order, :attempt) || 1}"

  @doc "The idempotency key of an order's `n`th refund, counting from 0 (design D9)."
  @spec refund_key(%{id: String.t()}, non_neg_integer()) :: String.t()
  def refund_key(%{id: id}, n) when is_integer(n) and n >= 0, do: "refund-#{id}-#{n}"
end
