defmodule PaymentProviders.Providers.Stripe do
  @moduledoc """
  Stripe Checkout as a provider. A payment's ref is its
  Checkout Session id; a notification is a webhook event whose signature
  verifies under `config :payment_providers, :webhook_secret`. A renewal is a PaymentIntent on the card the first payment saved,
  and its ref is the PaymentIntent id.
  """

  @behaviour PaymentProviders.Provider

  alias PaymentProviders.Money
  alias PaymentProviders.Stripe

  @events ~w(checkout.session.completed checkout.session.async_payment_succeeded)

  @impl true
  def id, do: "stripe"

  @impl true
  def name, do: "Stripe"

  @impl true
  def configured?(opts \\ []), do: Stripe.mode(opts) != :not_set_up

  @impl true
  def mode(opts \\ []), do: if(Stripe.mode(opts) == :live, do: :live, else: :test)

  @impl true
  def currencies, do: :any

  @impl true
  def secrets, do: ["STRIPE_SECRET_KEY", "STRIPE_WEBHOOK_SECRET"]

  @impl true
  def credential_fields, do: [:secret_key, :webhook_secret]

  @impl true
  def config(credentials),
    do: [secret_key: credentials[:secret_key], webhook_secret: credentials[:webhook_secret]]

  @impl true
  def hosts, do: ["api.stripe.com:443"]

  @impl true
  def refused_status, do: 400

  @impl true
  def start(order, return_url, key), do: start(order, return_url, key, [])

  @impl true
  def start(order, return_url, key, opts) do
    order = %{order | currency: String.downcase(order.currency)}

    case Stripe.create_session(
           order,
           return_url,
           return_url,
           Keyword.merge(opts,
             key: key,
             email: Map.get(order, :email),
             save_method: Keyword.get(opts, :save_method, false)
           )
         ) do
      {:ok, %{id: id, url: url}} -> {:ok, %{ref: id, redirect: url}}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "The webhook event types that name a payment to confirm."
  @spec events() :: [String.t()]
  def events, do: @events

  @impl true
  def notification(raw_body, headers, _ip, opts \\ []) do
    signature = header(headers, "stripe-signature")
    secret = PaymentProviders.Config.get(opts, :webhook_secret)

    case PaymentProviders.Webhook.verify(raw_body, signature, secret) do
      {:ok, %{"type" => type, "data" => %{"object" => %{"id" => id}}}}
      when is_binary(id) ->
        if type in @events, do: {:ok, id}, else: :ignore

      {:ok, _other} ->
        :ignore

      {:error, _reason} ->
        {:error, :unverified}
    end
  end

  @impl true
  def payment(ref, opts \\ [])

  def payment("pi_" <> _id = ref, opts) do
    with {:ok, intent} <- Stripe.retrieve_intent(ref, opts) do
      {:ok,
       %{
         status: intent_status(intent["status"]),
         amount: Stripe.from_stripe(intent["amount"], intent["currency"]),
         currency: intent["currency"] && Money.normalize(intent["currency"]),
         order_id: get_in(intent, ["metadata", "reference"])
       }}
    end
  end

  def payment(ref, opts) do
    with {:ok, session} <- Stripe.retrieve_session(ref, opts) do
      %{
        status: status(session),
        amount: Stripe.from_stripe(session["amount_total"], session["currency"]),
        currency: session["currency"] && Money.normalize(session["currency"]),
        order_id: session["client_reference_id"]
      }
      |> saved(session, opts)
    end
  end

  defp saved(
         payment,
         %{
           "payment_status" => "paid",
           "customer" => customer,
           "payment_intent" => intent
         },
         opts
       )
       when is_binary(customer) and is_binary(intent) do
    case Stripe.retrieve_intent(intent, opts) do
      {:ok, %{"payment_method" => method, "setup_future_usage" => "off_session"}}
      when is_binary(method) ->
        {:ok, Map.put(payment, :method, customer <> "/" <> method)}

      {:ok, _not_saved} ->
        {:ok, payment}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp saved(payment, _session, _opts), do: {:ok, payment}

  @doc """
  Charges the saved card `method`, `"<customer>/<payment method>"`, off-session
  once per `key`. A card the bank wants the customer to confirm answers
  `:requires_action`, with the page Stripe offers for it or `nil`; a
  refused one is declined with Stripe's reason.
  """
  @impl true
  def charge(method, %{amount: amount, currency: currency} = charge, key, opts \\ []) do
    with [customer, card] <- String.split(method, "/", parts: 2),
         {:ok, intent} <-
           Stripe.charge_intent(
             customer,
             card,
             amount,
             currency,
             Map.get(charge, :reference),
             key,
             opts
           ) do
      case intent do
        %{"id" => id, "status" => "requires_action"} -> {:requires_action, id, action_url(intent)}
        %{"status" => "requires_payment_method"} -> {:declined, declined(intent)}
        %{"id" => id} -> {:ok, id}
      end
    else
      [_unsplit] ->
        {:declined, "unknown payment method"}

      {:error, {:stripe, 402, %{"error" => %{"code" => "authentication_required"} = error}}} ->
        {:requires_action, get_in(error, ["payment_intent", "id"]),
         action_url(error["payment_intent"])}

      {:error, {:stripe, 400, %{"error" => %{"code" => "resource_missing"}}}} ->
        {:declined, "resource_missing"}

      {:error, {:stripe, 402, %{"error" => error}}} ->
        {:declined, error["decline_code"] || error["code"] || "card_declined"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp action_url(%{"next_action" => %{"redirect_to_url" => %{"url" => url}}})
       when is_binary(url), do: url

  defp action_url(_intent), do: nil

  defp declined(intent),
    do: get_in(intent, ["last_payment_error", "decline_code"]) || "card_declined"

  defp intent_status("succeeded"), do: :succeeded
  defp intent_status("canceled"), do: :canceled
  defp intent_status("requires_payment_method"), do: :canceled
  defp intent_status(_processing), do: :pending

  @impl true
  def refund(ref, %{amount: amount}, key, opts \\ []), do: Stripe.refund(ref, amount, key, opts)

  @impl true
  def refund_status(refund_ref, opts \\ []) do
    with {:ok, refund} <- Stripe.retrieve_refund(refund_ref, opts) do
      {:ok,
       case refund["status"] do
         "succeeded" -> :succeeded
         status when status in ["failed", "canceled"] -> :canceled
         _pending -> :pending
       end}
    end
  end

  defp status(%{"payment_status" => "paid"}), do: :succeeded
  defp status(%{"status" => "expired"}), do: :canceled
  defp status(_open), do: :pending

  defp header(headers, name) do
    Enum.find_value(headers, fn {key, value} -> String.downcase(key) == name && value end)
  end
end
