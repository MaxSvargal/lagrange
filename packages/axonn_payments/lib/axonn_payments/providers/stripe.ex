defmodule AxonnPayments.Providers.Stripe do
  @moduledoc """
  Stripe Checkout as a provider (`design/FR-334`). A payment's ref is its
  Checkout Session id; a notification is a webhook event whose signature
  verifies under `config :axonn_payments, :webhook_secret`.
  """

  @behaviour AxonnPayments.Provider

  alias AxonnPayments.Confirm
  alias AxonnPayments.Money
  alias AxonnPayments.Stripe

  @impl true
  def id, do: "stripe"

  @impl true
  def name, do: "Stripe"

  @impl true
  def configured?, do: Stripe.mode() != :not_set_up

  @impl true
  def mode, do: if(Stripe.mode() == :live, do: :live, else: :test)

  @impl true
  def currencies, do: :any

  @impl true
  def secrets, do: [AxonnPayments.secret_key_name(), AxonnPayments.webhook_secret_name()]

  @impl true
  def hosts, do: ["api.stripe.com:443"]

  @impl true
  def refused_status, do: 400

  @impl true
  def start(order, return_url, key) do
    order = %{order | currency: String.downcase(order.currency)}

    case Stripe.create_session(order, return_url, return_url,
           key: key,
           email: Map.get(order, :email)
         ) do
      {:ok, %{id: id, url: url}} -> {:ok, %{ref: id, redirect: url}}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def notification(raw_body, headers, _ip) do
    signature = header(headers, "stripe-signature")
    secret = Application.get_env(:axonn_payments, :webhook_secret)

    case AxonnPayments.Webhook.verify(raw_body, signature, secret) do
      {:ok, %{"type" => type, "data" => %{"object" => %{"id" => id}}}}
      when is_binary(id) ->
        if type in Confirm.events(), do: {:ok, id}, else: :ignore

      {:ok, _other} ->
        :ignore

      {:error, _reason} ->
        {:error, :unverified}
    end
  end

  @impl true
  def payment(ref) do
    with {:ok, session} <- Stripe.retrieve_session(ref) do
      {:ok,
       %{
         status: status(session),
         amount: session["amount_total"],
         currency: session["currency"] && Money.normalize(session["currency"]),
         order_id: session["client_reference_id"]
       }}
    end
  end

  @impl true
  def refund(ref, %{amount: amount}, key), do: Stripe.refund(ref, amount, key)

  @impl true
  def refund_status(refund_ref) do
    with {:ok, refund} <- Stripe.retrieve_refund(refund_ref) do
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
