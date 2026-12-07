defmodule PaymentProviders.Providers.YooKassa do
  @moduledoc """
  YooKassa's payments API v3 as a provider. A payment's
  ref is YooKassa's payment id. Requests carry Basic auth `shopId:secretKey`
  and an `Idempotence-Key`; amounts are decimal strings in rubles. Its
  notifications are unsigned, so one counts only from YooKassa's published
  addresses, as the caller's proxy plug sets `conn.remote_ip` (design D5).

  Config: `config :payment_providers, :yookassa, shop_id: ..., secret_key: ...,
  vat_code: ...`; `:yookassa_req_options` is merged into every request.
  """
  @moduledoc tier: :internal

  @behaviour PaymentProviders.Provider

  require Logger

  alias PaymentProviders.{Http, Money}

  @events ["payment.succeeded", "payment.canceled", "payment.waiting_for_capture"]
  @ranges [
    "185.71.76.0/27",
    "185.71.77.0/27",
    "77.75.153.0/25",
    "77.75.156.11",
    "77.75.156.35",
    "77.75.154.128/25",
    "2a02:5180::/32"
  ]

  @impl true
  def id, do: "yookassa"

  @impl true
  def name, do: "YooKassa"

  @impl true
  def configured?(opts \\ []), do: credentials(opts) != nil

  @impl true
  def mode(opts \\ []) do
    case credentials(opts) do
      {_shop, "test_" <> _rest} -> :test
      _live -> :live
    end
  end

  @impl true
  def currencies, do: ["RUB"]

  @impl true
  def secrets, do: ["YOOKASSA_SHOP_ID", "YOOKASSA_SECRET_KEY"]

  @impl true
  def credential_fields, do: [:shop_id, :secret_key]

  @impl true
  def settings_schema, do: [vat_code: [type: {:in, 1..12}]]

  @impl true
  def config(credentials),
    do: [
      yookassa: Enum.map(credential_fields() ++ [:vat_code], &{&1, credentials[&1]})
    ]

  @impl true
  def hosts, do: ["api.yookassa.ru:443"]

  @impl true
  def refused_status, do: 200

  @impl true
  def start(order, return_url, key), do: start(order, return_url, key, [])

  @impl true
  def start(order, return_url, key, opts) do
    body = %{
      amount: amount(order.total_cents, order.currency),
      capture: true,
      confirmation: %{type: "redirect", return_url: return_url},
      description: String.slice("Order #{order.id}", 0, 128),
      metadata: %{order_id: to_string(order.id), attempt: Map.get(order, :attempt) || 1}
    }

    body =
      case receipt(order, opts) do
        nil -> body
        receipt -> Map.put(body, :receipt, receipt)
      end

    body = if opts[:save_method], do: Map.put(body, :save_payment_method, true), else: body

    with {:ok, req} <- request(opts),
         {:ok, payment} <-
           Http.request(
             :yookassa,
             req,
             [
               method: :post,
               url: "/v3/payments",
               json: body,
               headers: key(key)
             ],
             opts
           ) do
      case payment do
        %{"id" => ref, "confirmation" => %{"confirmation_url" => url}} ->
          {:ok, %{ref: ref, redirect: url}}

        other ->
          {:error, {:yookassa, :no_confirmation, other}}
      end
    end
  end

  @impl true
  def notification(raw_body, _headers, ip, _opts \\ []) do
    if from_yookassa?(ip) do
      case Jason.decode(raw_body) do
        {:ok, %{"event" => event, "object" => %{"id" => ref}}}
        when event in @events and is_binary(ref) ->
          {:ok, ref}

        _other ->
          :ignore
      end
    else
      {:error, :unverified}
    end
  end

  @doc "Whether `ip` is one of the addresses YooKassa sends notifications from."
  @spec from_yookassa?(:inet.ip_address()) :: boolean()
  def from_yookassa?(ip), do: PaymentProviders.IpRange.in_any?(ip, @ranges)

  @impl true
  def payment(ref, opts \\ []) do
    with {:ok, req} <- request(opts),
         {:ok, payment} <-
           Http.request(
             :yookassa,
             req,
             [method: :get, url: "/v3/payments/" <> segment(ref)],
             opts
           ) do
      currency = get_in(payment, ["amount", "currency"])

      {:ok,
       %{
         status: status(payment["status"]),
         amount: cents(get_in(payment, ["amount", "value"]), currency),
         currency: currency && Money.normalize(currency),
         order_id: get_in(payment, ["metadata", "order_id"])
       }
       |> saved(payment)}
    end
  end

  defp saved(fetched, %{"payment_method" => %{"saved" => true, "id" => method}})
       when is_binary(method),
       do: Map.put(fetched, :method, method)

  defp saved(fetched, _payment), do: fetched

  @doc """
  Charges the saved payment method `method` without the customer, once per
  `key`, with a one-line receipt to the charge's `email` when receipts are
  on. A payment YooKassa cancels is declined with its reason; one that
  needs the customer answers its confirmation page.
  """
  @impl true
  def charge(method, %{amount: cents, currency: currency} = charge, key, opts \\ []) do
    body = %{
      amount: amount(cents, currency),
      capture: true,
      payment_method_id: method,
      description: String.slice(Map.get(charge, :description) || "Subscription", 0, 128),
      metadata: %{order_id: to_string(Map.get(charge, :reference))}
    }

    body =
      case receipt(charge_order(charge), opts) do
        nil -> body
        receipt -> Map.put(body, :receipt, receipt)
      end

    with {:ok, req} <- request(opts),
         {:ok, payment} <-
           Http.request(
             :yookassa,
             req,
             [
               method: :post,
               url: "/v3/payments",
               json: body,
               headers: key(key)
             ],
             opts
           ) do
      case payment do
        %{"status" => "canceled"} = payment ->
          {:declined, get_in(payment, ["cancellation_details", "reason"]) || "declined"}

        %{"id" => ref, "confirmation" => %{"confirmation_url" => url}} ->
          {:requires_action, ref, url}

        %{"id" => ref} ->
          {:ok, ref}

        other ->
          {:error, {:yookassa, :no_payment, other}}
      end
    end
  end

  @impl true
  def refund(ref, %{amount: cents, currency: currency}, key, opts \\ []) do
    body = %{payment_id: ref, amount: amount(cents, currency)}

    with {:ok, req} <- request(opts),
         {:ok, %{"id" => id}} <-
           Http.request(
             :yookassa,
             req,
             [
               method: :post,
               url: "/v3/refunds",
               json: body,
               headers: key(key)
             ],
             opts
           ) do
      {:ok, id}
    end
  end

  @impl true
  def refund_status(refund_ref, opts \\ []) do
    with {:ok, req} <- request(opts),
         {:ok, refund} <-
           Http.request(
             :yookassa,
             req,
             [method: :get, url: "/v3/refunds/" <> segment(refund_ref)],
             opts
           ) do
      {:ok,
       case refund["status"] do
         "succeeded" -> :succeeded
         "canceled" -> :canceled
         _pending -> :pending
       end}
    end
  end

  @doc "Whether payments carry a receipt (design D6), which needs the buyer's email."
  @spec receipts?(keyword()) :: boolean()
  def receipts?(opts \\ []), do: vat_code(opts) != nil

  @doc """
  The receipt YooKassa sends the buyer for `order`: one item per line at
  its unit price, under the configured VAT code. `nil` when receipts are
  off, or when the order has no email to send it to.
  """
  @spec receipt(map(), keyword()) :: map() | nil
  def receipt(order, opts \\ []) do
    case {vat_code(opts), present(Map.get(order, :email))} do
      {nil, _email} ->
        nil

      {_vat, nil} ->
        Logger.warning("YooKassa order #{order.id} has no email, so it is sent without a receipt")
        nil

      {vat, email} ->
        %{
          customer: %{email: email},
          items:
            Enum.map(order.lines, fn line ->
              %{
                description: String.slice(line.name, 0, 128),
                quantity: "#{line.quantity}.00",
                amount: amount(line.unit_cents, order.currency),
                vat_code: vat,
                payment_subject: "commodity",
                payment_mode: "full_payment"
              }
            end)
        }
    end
  end

  defp charge_order(charge) do
    %{
      id: to_string(Map.get(charge, :reference)),
      currency: charge.currency,
      email: Map.get(charge, :email),
      lines: [
        %{
          name: Map.get(charge, :description) || "Subscription",
          unit_cents: charge.amount,
          quantity: 1
        }
      ]
    }
  end

  defp vat_code(opts) do
    case PaymentProviders.Config.get(opts, :yookassa, [])[:vat_code] do
      code when is_integer(code) and code in 1..12 ->
        code

      code when is_binary(code) ->
        case Integer.parse(String.trim(code)) do
          {code, ""} when code in 1..12 -> code
          _invalid -> nil
        end

      _unset ->
        nil
    end
  end

  defp amount(cents, currency) do
    %{value: Money.to_decimal_string(cents, currency), currency: Money.normalize(currency)}
  end

  defp cents(value, currency) when is_binary(value) and is_binary(currency) do
    case Money.from_decimal_string(value, currency) do
      {:ok, cents} -> cents
      :error -> nil
    end
  end

  defp cents(_value, _currency), do: nil

  defp status("succeeded"), do: :succeeded
  defp status("canceled"), do: :canceled
  defp status("waiting_for_capture"), do: :waiting_for_capture
  defp status(_pending), do: :pending

  defp key(key), do: [{"idempotence-key", key}]

  defp segment(id), do: URI.encode(id, &URI.char_unreserved?/1)

  defp request(opts) do
    case credentials(opts) do
      nil ->
        {:error, :not_set_up}

      {shop_id, secret_key} ->
        {:ok,
         [
           base_url: "https://api.yookassa.ru",
           auth: {:basic, shop_id <> ":" <> secret_key}
         ]
         |> Keyword.merge(PaymentProviders.Config.get(opts, :yookassa_req_options, []))}
    end
  end

  defp credentials(opts) do
    config = PaymentProviders.Config.get(opts, :yookassa, [])

    case {present(config[:shop_id]), present(config[:secret_key])} do
      {shop, secret} when is_binary(shop) and is_binary(secret) -> {shop, secret}
      _unset -> nil
    end
  end

  defp present(value) when is_integer(value), do: Integer.to_string(value)
  defp present(value) when is_binary(value) and value != "", do: value
  defp present(_none), do: nil
end
