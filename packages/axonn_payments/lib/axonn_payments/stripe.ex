defmodule AxonnPayments.Stripe do
  @moduledoc """
  The two Stripe calls a checkout makes, over `Req`: create a Checkout
  Session for an order, and retrieve it.

  The key is `config :axonn_payments, :secret_key`, classified by
  `AxonnPayments.Key`. Without one, or with a value that is not a secret key
  (a pasted publishable key, say), `mode/0` is `:not_set_up` and nothing here
  reaches Stripe.

  Requests pin `Stripe-Version`, so a change to Stripe's API reaches an
  application only through a new version of this library.
  `config :axonn_payments, :req_options` is merged into every request; tests
  set `plug: AxonnPayments.Fake` there.
  """

  @version "2024-06-20"

  @type mode :: :not_set_up | :test | :live
  @type line :: %{
          required(:name) => String.t(),
          required(:unit_cents) => non_neg_integer(),
          required(:quantity) => pos_integer(),
          optional(:currency) => String.t()
        }
  @type order :: %{id: String.t(), currency: String.t(), lines: [line()]}

  @doc "What the configured key lets a checkout do."
  @spec mode() :: mode()
  def mode do
    case key() do
      nil -> :not_set_up
      key -> key |> AxonnPayments.Key.mode() |> usable()
    end
  end

  defp usable(:not_a_secret_key), do: :not_set_up
  defp usable(mode), do: mode

  @doc """
  A Checkout Session for `order`. Stripe returns the shopper to `success_url`
  with `{CHECKOUT_SESSION_ID}` filled in. The order's id is the session's
  `client_reference_id` and its idempotency key, so a retried request never
  opens a second session for one order. A line whose `currency` differs
  from the order's is refused as `:mixed_currency`: one session charges
  one currency.
  """
  @spec create_session(order(), String.t(), String.t()) ::
          {:ok, %{id: String.t(), url: String.t()}}
          | {:error, :not_set_up | :mixed_currency | term()}
  def create_session(order, success_url, cancel_url) do
    with :ok <- one_currency(order),
         {:ok, request} <- request() do
      request
      |> Req.post(
        url: "/v1/checkout/sessions",
        form:
          [
            {"mode", "payment"},
            {"client_reference_id", order.id},
            {"success_url", success_url},
            {"cancel_url", cancel_url}
          ] ++ line_items(order),
        headers: [{"idempotency-key", "checkout-" <> order.id}]
      )
      |> answer()
      |> case do
        {:ok, %{"id" => id, "url" => url}} -> {:ok, %{id: id, url: url}}
        {:ok, other} -> {:error, {:unexpected, other}}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc "The Checkout Session `id`, as Stripe has it now."
  @spec retrieve_session(String.t()) ::
          {:ok, map()} | {:error, :not_set_up | :mixed_currency | term()}
  def retrieve_session(id) when is_binary(id) do
    with {:ok, request} <- request() do
      request
      |> Req.get(url: "/v1/checkout/sessions/" <> URI.encode(id, &URI.char_unreserved?/1))
      |> answer()
    end
  end

  defp answer({:ok, %Req.Response{status: 200, body: %{} = body}}), do: {:ok, body}
  defp answer({:ok, response}), do: {:error, {:stripe, response.status, response.body}}
  defp answer({:error, reason}), do: {:error, reason}

  defp one_currency(order) do
    if Enum.all?(order.lines, &(Map.get(&1, :currency, order.currency) == order.currency)),
      do: :ok,
      else: {:error, :mixed_currency}
  end

  defp line_items(order) do
    order.lines
    |> Enum.with_index()
    |> Enum.flat_map(fn {line, index} ->
      prefix = "line_items[#{index}]"

      [
        {"#{prefix}[quantity]", Integer.to_string(line.quantity)},
        {"#{prefix}[price_data][currency]", order.currency},
        {"#{prefix}[price_data][unit_amount]", Integer.to_string(line.unit_cents)},
        {"#{prefix}[price_data][product_data][name]", line.name}
      ]
    end)
  end

  defp request do
    case {mode(), key()} do
      {:not_set_up, _key} ->
        {:error, :not_set_up}

      {_mode, key} ->
        {:ok,
         [
           base_url: "https://api.stripe.com",
           auth: {:bearer, key},
           headers: [{"stripe-version", @version}],
           retry: false,
           receive_timeout: 15_000
         ]
         |> Keyword.merge(Application.get_env(:axonn_payments, :req_options, []))
         |> Req.new()}
    end
  end

  defp key do
    case Application.get_env(:axonn_payments, :secret_key) do
      key when is_binary(key) and key != "" -> key
      _unset -> nil
    end
  end
end
