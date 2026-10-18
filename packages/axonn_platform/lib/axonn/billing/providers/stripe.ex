defmodule Axonn.Billing.Providers.Stripe do
  @moduledoc """
  Stripe, through a thin `Req` client.

  Every call goes through `Axonn.Billing.Providers.Stripe.Request`, which pins
  `Stripe-Version`; every write sends an `Idempotency-Key`. Overage goes
  to a Billing Meter (`POST /v1/billing/meter_events`) whose `identifier` is
  the usage report's key.

  Webhooks are verified by `AxonnPayments.Webhook.verify/4`, the one
  verifier (`billing/FR-011`).
  """
  @behaviour Axonn.Billing.Provider
  @behaviour Axonn.Webhooks.Inbound

  require Logger

  alias Axonn.Billing
  alias Axonn.Billing.Providers.Stripe.Request
  alias Axonn.Billing.Secret

  @impl true
  def key, do: "stripe"

  # -- Webhooks ---------------------------------------------------------------

  @impl true
  def verify_webhook(raw_body, headers, now \\ System.os_time(:second)) do
    case AxonnPayments.Webhook.verify(raw_body, signature(headers), webhook_secret(), now: now) do
      {:ok, event} ->
        {:ok, [to_event(event)]}

      {:error, reason} ->
        Logger.warning("Stripe billing webhook refused: #{reason}")
        {:error, :unverified}
    end
  end

  @impl Axonn.Webhooks.Inbound
  def verify(raw_body, headers, secret) do
    case AxonnPayments.Webhook.verify(raw_body, signature(headers), secret || webhook_secret()) do
      {:ok, _event} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def available?, do: Billing.provider() == __MODULE__

  @impl Axonn.Webhooks.Inbound
  def normalize(payload), do: to_event(payload)

  @impl Axonn.Webhooks.Inbound
  def idempotency_key(%{"id" => id}), do: id

  @impl Axonn.Webhooks.Inbound
  def handle(event) do
    case Billing.store_event(key(), event) do
      {:ok, _stored} -> :ok
      {:error, error} -> {:error, error}
    end
  end

  defp signature(headers) do
    case List.keyfind(headers, "stripe-signature", 0) do
      {_, value} -> value
      nil -> nil
    end
  end

  defp webhook_secret do
    case Billing.webhook_secret() do
      %Secret{} = secret -> Secret.reveal(secret)
      _none -> nil
    end
  end

  defp to_event(%{"id" => ref, "type" => type, "created" => created} = event) do
    object = get_in(event, ["data", "object"]) || %{}

    %{
      ref: ref,
      type: type,
      occurred_at: DateTime.from_unix!(created),
      customer_ref: customer(object),
      subscription: subscription(object)
    }
  end

  defp customer(%{"object" => "customer", "id" => id}), do: id
  defp customer(%{"customer" => id}) when is_binary(id), do: id
  defp customer(_object), do: nil

  defp subscription(%{"object" => "subscription"} = sub) do
    item = licensed_item(sub) || %{}

    %{
      ref: sub["id"],
      status: status(sub["status"]),
      price: get_in(item, ["price", "id"]),
      # The pinned version carries the period on the item; older ones on the
      # subscription.
      current_period_start: unix(sub["current_period_start"] || item["current_period_start"]),
      current_period_end: unix(sub["current_period_end"] || item["current_period_end"])
    }
  end

  defp subscription(_object), do: nil

  # The licensed item names the plan; a metered item beside it carries the
  # overage price, and Stripe does not promise which comes first.
  defp licensed_item(sub) do
    items = sub |> get_in(["items", "data"]) |> List.wrap()

    Enum.find(items, &(get_in(&1, ["price", "recurring", "usage_type"]) != "metered")) ||
      List.first(items)
  end

  # Stripe's statuses onto the platform's five.
  defp status(status) when status in ~w(trialing active past_due canceled incomplete), do: status
  defp status("unpaid"), do: "past_due"
  defp status("incomplete_expired"), do: "canceled"
  defp status("paused"), do: "incomplete"
  defp status(_other), do: "incomplete"

  defp unix(nil), do: nil
  defp unix(seconds) when is_integer(seconds), do: DateTime.from_unix!(seconds)

  # -- Calls ------------------------------------------------------------------

  @impl true
  def create_customer(tenant) do
    with {:ok, %{"id" => id}} <-
           post(
             "/v1/customers",
             [{"name", tenant.name}, {"metadata[tenant_id]", tenant.id}],
             "customer-#{tenant.id}"
           ) do
      {:ok, id}
    end
  end

  @impl true
  def checkout_url(customer_ref, refs, success_url, cancel_url) do
    with {:ok, %{"data" => open}} <-
           request(
             :get,
             "/v1/checkout/sessions?" <>
               URI.encode_query(%{"customer" => customer_ref, "status" => "open"}),
             [],
             nil
           ) do
      {same, other} =
        Enum.split_with(open, &(get_in(&1, ["metadata", "price"]) == refs["price"]))

      {keep, extra} =
        case same do
          [first | rest] -> {first, rest}
          [] -> {nil, []}
        end

      with :ok <- expire_sessions(other ++ extra) do
        case keep do
          %{"url" => url} when is_binary(url) -> {:ok, url}
          _none -> create_session(customer_ref, refs, success_url, cancel_url)
        end
      end
    end
  end

  defp expire_sessions(sessions) do
    Enum.reduce_while(sessions, :ok, fn %{"id" => id}, :ok ->
      case post("/v1/checkout/sessions/#{id}/expire", [], Ash.UUID.generate()) do
        {:ok, _} -> {:cont, :ok}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp create_session(customer_ref, refs, success_url, cancel_url) do
    metered =
      case refs["meter_price"] do
        nil -> []
        price -> [{"line_items[1][price]", price}]
      end

    form =
      [
        {"mode", "subscription"},
        {"customer", customer_ref},
        {"line_items[0][price]", refs["price"]},
        {"line_items[0][quantity]", "1"},
        {"metadata[price]", refs["price"]},
        {"success_url", success_url},
        {"cancel_url", cancel_url}
      ] ++ metered

    with {:ok, %{"url" => url}} <- post("/v1/checkout/sessions", form, Ash.UUID.generate()) do
      {:ok, url}
    end
  end

  @impl true
  def portal_url(customer_ref, return_url) do
    form = [{"customer", customer_ref}, {"return_url", return_url}]

    with {:ok, %{"url" => url}} <- post("/v1/billing_portal/sessions", form, Ash.UUID.generate()) do
      {:ok, url}
    end
  end

  @impl true
  def change_plan(subscription_ref, refs, key) do
    with {:ok, sub} <- request(:get, "/v1/subscriptions/#{subscription_ref}", [], nil),
         %{"id" => item} <- licensed_item(sub) || {:error, :no_items},
         {:ok, _} <-
           post("/v1/subscriptions/#{subscription_ref}", plan_items(sub, item, refs), key) do
      :ok
    end
  end

  defp plan_items(sub, licensed_id, refs) do
    fixed = [{"items[0][id]", licensed_id}, {"items[0][price]", refs["price"]}]

    case {metered_item(sub, licensed_id), refs["meter_price"]} do
      {nil, nil} -> fixed
      {nil, price} -> fixed ++ [{"items[1][price]", price}]
      {metered, nil} -> fixed ++ [{"items[1][id]", metered["id"]}, {"items[1][deleted]", "true"}]
      {metered, price} -> fixed ++ [{"items[1][id]", metered["id"]}, {"items[1][price]", price}]
    end
  end

  defp metered_item(sub, licensed_id) do
    sub
    |> get_in(["items", "data"])
    |> List.wrap()
    |> Enum.find(
      &(&1["id"] != licensed_id and get_in(&1, ["price", "recurring", "usage_type"]) == "metered")
    )
  end

  @impl true
  def fetch_subscription(subscription_ref) do
    case request(:get, "/v1/subscriptions/#{subscription_ref}", [], nil) do
      {:ok, %{"object" => "subscription"} = sub} -> {:ok, subscription(sub)}
      {:ok, _other} -> {:error, :unexpected_answer}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def cancel(subscription_ref, key) do
    with {:ok, _} <- request(:delete, "/v1/subscriptions/#{subscription_ref}", [], key), do: :ok
  end

  @impl true
  def credit(customer_ref, amount, key) do
    form = [{"amount", to_string(-amount)}, {"currency", currency()}]

    with {:ok, _} <- post("/v1/customers/#{customer_ref}/balance_transactions", form, key),
         do: :ok
  end

  @impl true
  def report_usage(customer_ref, tokens, key) do
    form = [
      {"event_name", config(:meter_event_name, "axonn_tokens")},
      {"payload[stripe_customer_id]", customer_ref},
      {"payload[value]", to_string(tokens)},
      {"identifier", key}
    ]

    with {:ok, _} <- post("/v1/billing/meter_events", form, key), do: :ok
  end

  defp post(path, form, key), do: request(:post, path, form, key)

  defp request(method, path, form, key) do
    Request.request(method, path, secret_key(),
      form: if(method != :get and form != [], do: form),
      idempotency_key: key,
      req_options: config(:req_options, [])
    )
  end

  defp secret_key do
    case Billing.secret_key() do
      %Secret{} = secret -> Secret.reveal(secret)
      nil -> ""
    end
  end

  defp currency, do: Atom.to_string(Axonn.Product.Declaration.identity().currency)

  defp config(key, default) do
    :axonn |> Axonn.Config.get_env(Billing, []) |> Keyword.get(key, default)
  end
end
