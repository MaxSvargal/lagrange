defmodule Lagrange.Billing.Conversion do
  @moduledoc """
  Takes over a Stripe-owned subscription at its period end (`billing/FR-021`,
  design D5): reads its customer, default method, currency and period, has
  Stripe cancel it at period end, and converts the row so `renew` charges
  the next period with that method.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Billing
  alias Lagrange.Billing.Providers.Stripe.Request
  alias Lagrange.Billing.{Secret, Subscription}
  alias Lagrange.Billing.Workers.Renew

  @doc "The provider-owned subscriptions still to convert, soonest period end first."
  @spec pending() :: [Subscription.t()]
  def pending do
    Subscription
    |> Ash.Query.filter(
      not is_nil(subscription_ref) and is_nil(converted_at) and status != :canceled
    )
    |> Ash.Query.sort(current_period_end: :asc)
    |> Ash.read!(authorize?: false)
  end

  @doc "Queues the conversion of every pending subscription: `{:ok, count}`."
  @spec enqueue() :: {:ok, non_neg_integer()}
  def enqueue do
    jobs = Enum.map(pending(), &Billing.Workers.Convert.new(%{"subscription_id" => &1.id}))
    {:ok, jobs |> Oban.insert_all() |> length()}
  end

  @doc """
  What converting every pending subscription would store, read from Stripe
  without changing anything there or here: one line per row, then the count.
  """
  @spec dry_run() :: String.t()
  def dry_run do
    rows = pending()
    Enum.map_join(rows, "\n", &preview/1) <> "\n#{length(rows)} subscription(s) to convert"
  end

  defp preview(subscription) do
    head =
      "#{subscription.id} tenant #{subscription.tenant_id} #{subscription.subscription_ref} " <>
        "#{subscription.status} ends #{DateTime.to_iso8601(subscription.current_period_end)}"

    case read(subscription.subscription_ref) do
      {:ok, sub} ->
        stored = taken_over(sub)
        method = stored.method_ref || "none: renews as a failed payment"
        "#{head}: method #{method}, #{stored.currency}"

      {:error, reason} ->
        "#{head}: unreadable at Stripe (#{inspect(reason)})"
    end
  end

  @doc "Converts `subscription`; converting one already converted changes nothing."
  @spec convert(Subscription.t()) :: {:ok, Subscription.t()} | {:error, term()}
  def convert(%Subscription{converted_at: %DateTime{}} = subscription), do: {:ok, subscription}

  def convert(%Subscription{subscription_ref: ref} = subscription) when is_binary(ref) do
    with {:ok, sub} <- read(ref),
         {:ok, _stopped} <-
           request(:post, "/v1/subscriptions/#{ref}",
             form: [{"cancel_at_period_end", "true"}],
             idempotency_key: "convert-#{subscription.id}"
           ),
         {:ok, converted} <-
           Billing.convert_subscription(subscription, taken_over(sub), authorize?: false),
         {:ok, _job} <- Renew.schedule(converted.id, converted.current_period_end) do
      {:ok, converted}
    end
  end

  defp read(ref),
    do: request(:get, "/v1/subscriptions/#{ref}", params: [{"expand[]", "customer"}])

  defp taken_over(sub) do
    item = sub |> get_in(["items", "data"]) |> List.wrap() |> List.first() || %{}

    %{
      method_ref: method(sub),
      currency: LagrangePayments.Money.normalize(sub["currency"]),
      current_period_start: unix(sub["current_period_start"] || item["current_period_start"]),
      current_period_end: unix(sub["current_period_end"] || item["current_period_end"])
    }
  end

  # A converted row without a method renews as a failed payment, never cancelled.
  defp method(sub) do
    customer = sub["customer"]
    customer_id = if is_map(customer), do: customer["id"], else: customer

    method =
      id(sub["default_payment_method"]) ||
        (is_map(customer) && id(get_in(customer, ["invoice_settings", "default_payment_method"])))

    if is_binary(customer_id) and is_binary(method), do: customer_id <> "/" <> method
  end

  defp id(%{"id" => id}), do: id
  defp id(id) when is_binary(id), do: id
  defp id(_none), do: nil

  defp unix(seconds) when is_integer(seconds), do: DateTime.from_unix!(seconds)
  defp unix(_none), do: nil

  defp request(method, path, opts) do
    secret =
      case Billing.secret_key() do
        %Secret{} = secret -> Secret.reveal(secret)
        nil -> ""
      end

    req_options = :lagrange_billing |> Lagrange.Config.moved_env(Billing, []) |> Keyword.get(:req_options, [])
    Request.request(method, path, secret, Keyword.put(opts, :req_options, req_options))
  end
end
