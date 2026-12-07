defmodule PaymentProviders.Stripe do
  @moduledoc """
  The Stripe calls a checkout makes, over `Req`: create a Checkout Session
  for an order and retrieve it, and refund its payment.

  The key is `config :payment_providers, :secret_key`, classified by
  `PaymentProviders.Key`. Without one, or with a value that is not a secret key
  (a pasted publishable key, say), `mode/0` is `:not_set_up` and nothing here
  reaches Stripe.

  Amounts are minor units as `PaymentProviders.Money` counts them. ISK and
  UGX, zero-decimal there, still go to Stripe as two-decimal values;
  `to_stripe/2` and `from_stripe/2` convert at this edge.

  Requests pin `Stripe-Version`, so a change to Stripe's API reaches an
  application only through a new version of this library.
  `config :payment_providers, :req_options` is merged into every request; tests
  set `plug: PaymentProviders.Fake` there.
  """

  @version "2025-08-27.basil"
  @api_base "https://api.stripe.com"

  @hundredfold ~w(ISK UGX)

  alias PaymentProviders.Http

  @type mode :: :not_set_up | :test | :live
  @type line :: %{
          required(:name) => String.t(),
          required(:unit_cents) => non_neg_integer(),
          required(:quantity) => pos_integer(),
          optional(:currency) => String.t()
        }
  @type order :: %{id: String.t(), currency: String.t(), lines: [line()]}

  @doc "The pinned API version."
  @spec version() :: String.t()
  def version, do: @version

  @doc """
  The options every request to Stripe under `key` starts from: the API's
  base URL, bearer auth, the pinned `stripe-version`, no retry, and
  `config :payment_providers, :req_options` merged last.
  """
  @spec request_options(String.t() | nil, keyword()) :: keyword()
  def request_options(key, opts \\ []) do
    Keyword.merge(
      [
        base_url: @api_base,
        auth: {:bearer, key || ""},
        headers: [{"stripe-version", @version}],
        retry: false
      ],
      PaymentProviders.Config.get(opts, :req_options, [])
    )
  end

  @doc "What the configured key lets a checkout do."
  @spec mode(keyword()) :: mode()
  def mode(opts \\ []) do
    case key(opts) do
      nil -> :not_set_up
      key -> key |> PaymentProviders.Key.mode() |> usable()
    end
  end

  defp usable(:not_a_secret_key), do: :not_set_up
  defp usable(mode), do: mode

  @doc """
  A Checkout Session for `order`. Stripe returns the shopper to `success_url`
  with `{CHECKOUT_SESSION_ID}` filled in. The order's id is the session's
  `client_reference_id`, and `opts[:key]` (`"checkout-<id>"` unset) its
  idempotency key, so a retried request never opens a second session for
  one attempt. `opts[:email]` prefills the payment page. Every line is
  charged in the order's currency.
  """
  @spec create_session(order(), String.t(), String.t(), keyword()) ::
          {:ok, %{id: String.t(), url: String.t()}}
          | {:error, :not_set_up | term()}
  def create_session(order, success_url, cancel_url, opts \\ []) do
    key = Keyword.get(opts, :key) || "checkout-" <> order.id

    with {:ok, base} <- request(opts) do
      :stripe
      |> Http.request(
        base,
        [
          method: :post,
          url: "/v1/checkout/sessions",
          form:
            [
              {"mode", "payment"},
              {"client_reference_id", order.id},
              {"success_url", success_url},
              {"cancel_url", cancel_url}
            ] ++ email(opts[:email]) ++ save_method(opts[:save_method]) ++ line_items(order),
          headers: [{"idempotency-key", key}]
        ],
        opts
      )
      |> case do
        {:ok, %{"id" => id, "url" => url}} -> {:ok, %{id: id, url: url}}
        {:ok, other} -> {:error, {:unexpected, other}}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc "The Checkout Session `id`, as Stripe has it now."
  @spec retrieve_session(String.t(), keyword()) ::
          {:ok, map()} | {:error, :not_set_up | term()}
  def retrieve_session(id, opts \\ []) when is_binary(id) do
    with {:ok, base} <- request(opts) do
      Http.request(
        :stripe,
        base,
        [
          method: :get,
          url: "/v1/checkout/sessions/" <> URI.encode(id, &URI.char_unreserved?/1)
        ],
        opts
      )
    end
  end

  @doc """
  Refunds `amount` minor units of PaymentIntent `ref`, or of the payment
  behind Checkout Session `ref`, once per `key`. Returns the refund's id.
  """
  @spec refund(String.t(), pos_integer(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, term()}
  def refund(ref, amount, key, opts \\ []) when is_integer(amount) and amount > 0 do
    with {:ok, %{"payment_intent" => intent} = session} when is_binary(intent) <- paid(ref, opts),
         {:ok, base} <- request(opts),
         {:ok, %{"id" => id}} <-
           Http.request(
             :stripe,
             base,
             [
               method: :post,
               url: "/v1/refunds",
               form: [
                 {"payment_intent", intent},
                 {"amount", stripe_amount(amount, session["currency"] || "")}
               ],
               headers: [{"idempotency-key", key}]
             ],
             opts
           ) do
      {:ok, id}
    else
      {:ok, other} -> {:error, {:unexpected, other}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp paid("pi_" <> _id = ref, opts) do
    with {:ok, intent} <- retrieve_intent(ref, opts),
         do: {:ok, Map.put(intent, "payment_intent", ref)}
  end

  defp paid(session_id, opts), do: retrieve_session(session_id, opts)

  @doc "The refund `id`, as Stripe has it now."
  @spec retrieve_refund(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def retrieve_refund(id, opts \\ []) when is_binary(id) do
    with {:ok, base} <- request(opts) do
      Http.request(
        :stripe,
        base,
        [
          method: :get,
          url: "/v1/refunds/" <> URI.encode(id, &URI.char_unreserved?/1)
        ],
        opts
      )
    end
  end

  @doc """
  Charges `amount` minor units of `currency` to the saved card `method` of
  `customer`, off-session and once per `key`: a PaymentIntent confirmed at
  once, its `metadata[reference]` set to `reference`.
  """
  @spec charge_intent(
          String.t(),
          String.t(),
          pos_integer(),
          String.t(),
          String.t() | nil,
          String.t(),
          keyword()
        ) ::
          {:ok, map()} | {:error, term()}
  def charge_intent(customer, method, amount, currency, reference, key, opts \\ [])
      when is_integer(amount) and amount > 0 do
    with {:ok, base} <- request(opts) do
      Http.request(
        :stripe,
        base,
        [
          method: :post,
          url: "/v1/payment_intents",
          form: [
            {"amount", stripe_amount(amount, currency)},
            {"currency", String.downcase(currency)},
            {"customer", customer},
            {"payment_method", method},
            {"off_session", "true"},
            {"confirm", "true"},
            {"metadata[reference]", to_string(reference)}
          ],
          headers: [{"idempotency-key", key}]
        ],
        opts
      )
    end
  end

  @doc "The PaymentIntent `id`, as Stripe has it now."
  @spec retrieve_intent(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def retrieve_intent(id, opts \\ []) when is_binary(id) do
    with {:ok, base} <- request(opts) do
      Http.request(
        :stripe,
        base,
        [
          method: :get,
          url: "/v1/payment_intents/" <> URI.encode(id, &URI.char_unreserved?/1)
        ],
        opts
      )
    end
  end

  @doc "`amount` minor units of `currency` as Stripe's API takes them."
  @spec to_stripe(integer(), String.t()) :: integer()
  def to_stripe(amount, currency) when is_integer(amount),
    do: if(hundredfold?(currency), do: amount * 100, else: amount)

  @doc """
  An `amount` Stripe gives in `currency`, as minor units; `nil` for one
  that is not a whole unit of a currency Stripe counts in hundredths.
  """
  @spec from_stripe(integer() | nil, String.t() | nil) :: integer() | nil
  def from_stripe(amount, currency) when is_integer(amount) and is_binary(currency) do
    cond do
      not hundredfold?(currency) -> amount
      rem(amount, 100) == 0 -> div(amount, 100)
      true -> nil
    end
  end

  def from_stripe(amount, _currency), do: amount

  defp hundredfold?(currency), do: PaymentProviders.Money.normalize(currency) in @hundredfold

  defp stripe_amount(amount, currency), do: amount |> to_stripe(currency) |> Integer.to_string()

  defp save_method(true),
    do: [
      {"customer_creation", "always"},
      {"payment_intent_data[setup_future_usage]", "off_session"}
    ]

  defp save_method(_no), do: []

  defp email(email) when is_binary(email) and email != "", do: [{"customer_email", email}]
  defp email(_none), do: []

  defp line_items(order) do
    order.lines
    |> Enum.with_index()
    |> Enum.flat_map(fn {line, index} ->
      prefix = "line_items[#{index}]"

      [
        {"#{prefix}[quantity]", Integer.to_string(line.quantity)},
        {"#{prefix}[price_data][currency]", order.currency},
        {"#{prefix}[price_data][unit_amount]", stripe_amount(line.unit_cents, order.currency)},
        {"#{prefix}[price_data][product_data][name]", line.name}
      ]
    end)
  end

  defp request(opts) do
    case {mode(opts), key(opts)} do
      {:not_set_up, _key} ->
        {:error, :not_set_up}

      {_mode, key} ->
        {:ok, request_options(key, opts)}
    end
  end

  defp key(opts) do
    case PaymentProviders.Config.get(opts, :secret_key) do
      key when is_binary(key) and key != "" -> key
      _unset -> nil
    end
  end
end
