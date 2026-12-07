defmodule PaymentProviders.Providers.Tochka do
  @moduledoc """
  Tochka Bank's internet acquiring API as a provider (`billing/FR-1957`).
  A payment's ref is Tochka's `operationId`. Calls carry the merchant's JWT
  key as a bearer token; amounts are rubles. Tochka takes no idempotency
  key, so `paymentLinkId` names the order attempt. Its webhook is a JWT
  checked against Tochka's RS256 key (`billing/FR-1958`), and the sweep
  asks as well, since webhooks arrive only once the merchant registers one.
  Tochka's hosts chain to the Russian Trusted Root CA, trusted here beside
  the system's roots.

  Config: `config :payment_providers, :tochka, jwt: ..., customer_code: ...,
  merchant_id: ..., vat_type: ..., webhook_key: ...`. The key
  `sandbox.jwt.token` is Tochka's sandbox; `vat_type` turns on receipts
  (`billing/FR-1960`); `webhook_key` is a JWK replacing Tochka's published
  key. `:tochka_req_options` is merged into every request.
  """
  @moduledoc tier: :public

  @behaviour PaymentProviders.Provider

  require Logger

  alias PaymentProviders.{Config, Http, Money}

  @sandbox_jwt "sandbox.jwt.token"
  @base_urls %{
    live: "https://enter.tochka.com/uapi",
    test: "https://enter.tochka.com/sandbox/v2"
  }
  @link_id_max 45
  @purpose_max 140
  @item_name_max 256
  @vat_types ~w(none vat0 vat5 vat7 vat10 vat22 vat105 vat107 vat110 vat122)
  @succeeded ~w(APPROVED ON-REFUND REFUNDED REFUNDED_PARTIALLY)
  @tochka_key %{
    "kty" => "RSA",
    "e" => "AQAB",
    "n" =>
      "rwm77av7GIttq-JF1itEgLCGEZW_zz16RlUQVYlLbJtyRSu61fCec_rroP6PxjXU2uLzUOaGaLgAPeUZAJrGuVp9nryKgbZceHckdHDYgJd9TsdJ1MYUsXaOb9joN9vmsCscBx1lwSlFQyNQsHUsrjuDk-opf6RCuazRQ9gkoDCX70HV8WBMFoVm-YWQKJHZEaIQxg_DU4gMFyKRkDGKsYKA0POL-UgWA1qkg6nHY5BOMKaqxbc5ky87muWB5nNk4mfmsckyFv9j1gBiXLKekA_y4UwG2o1pbOLpJS3bP_c95rm4M9ZBmGXqfOQhbjz8z-s9C11i-jmOQ2ByohS-ST3E5sqBzIsxxrxyQDTw--bZNhzpbciyYW4GfkkqyeYoOPd_84jPTBDKQXssvj8ZOj2XboS77tvEO1n1WlwUzh8HPCJod5_fEgSXuozpJtOggXBv0C2ps7yXlDZf-7Jar0UYc_NJEHJF-xShlqd6Q3sVL02PhSCM-ibn9DN9BKmD"
  }

  @root_path Path.expand("../../../priv/tochka/russian_trusted_root_ca.pem", __DIR__)
  @external_resource @root_path
  @root_der @root_path |> File.read!() |> :public_key.pem_decode() |> hd() |> elem(1)

  @impl true
  def id, do: "tochka"

  @impl true
  def name, do: "Tochka Bank"

  @impl true
  def configured?(opts \\ []), do: credentials(opts) != nil

  @impl true
  def mode(opts \\ []) do
    case credentials(opts) do
      {@sandbox_jwt, _code} -> :test
      _live -> :live
    end
  end

  @impl true
  def currencies, do: ["RUB"]

  @impl true
  def secrets, do: ["TOCHKA_JWT", "TOCHKA_CUSTOMER_CODE"]

  @impl true
  def credential_fields, do: [:jwt, :customer_code]

  @impl true
  def settings_schema, do: [vat_type: [type: {:in, @vat_types}], merchant_id: [type: :string]]

  @impl true
  def config(credentials),
    do: [
      tochka: Enum.map(credential_fields() ++ [:vat_type, :merchant_id], &{&1, credentials[&1]})
    ]

  @impl true
  def hosts, do: ["enter.tochka.com:443"]

  @impl true
  def refused_status, do: 400

  @impl true
  def notifies?, do: false

  @impl true
  def start(order, return_url, key), do: start(order, return_url, key, [])

  @impl true
  def start(order, return_url, key, opts) do
    with :ok <- taken(order.currency),
         {:ok, req, {_jwt, code}} <- request(opts) do
      body =
        %{
          customerCode: code,
          amount: amount(order.total_cents),
          purpose: purpose(order),
          redirectUrl: return_url,
          failRedirectUrl: return_url,
          paymentMode: ["card", "sbp"],
          paymentLinkId: link_id(order, key)
        }
        |> put_present(:merchantId, present(env(opts)[:merchant_id]))

      {url, body} =
        case receipt(order, opts) do
          nil -> {"/acquiring/v1.0/payments", body}
          receipt -> {"/acquiring/v1.0/payments_with_receipt", Map.merge(body, receipt)}
        end

      case Http.request(:tochka, req, [method: :post, url: url, json: %{"Data" => body}], opts) do
        {:ok, %{"Data" => %{"operationId" => ref, "paymentLink" => link}}}
        when is_binary(ref) and is_binary(link) ->
          {:ok, %{ref: ref, redirect: link}}

        {:ok, other} ->
          {:error, {:tochka, :no_link, other}}

        error ->
          error
      end
    end
  end

  @impl true
  def notification(raw_body, _headers, _ip, opts \\ []) do
    case verified(String.trim(raw_body), opts) do
      {:ok, %{"webhookType" => "acquiringInternetPayment", "operationId" => ref} = claims}
      when is_binary(ref) ->
        if ours?(claims, opts), do: {:ok, ref}, else: :ignore

      {:ok, _other} ->
        :ignore

      :error ->
        {:error, :unverified}
    end
  end

  @impl true
  def payment(ref, opts \\ []) do
    with {:ok, operation} <- operation(ref, opts) do
      {:ok,
       %{
         status: status(operation["status"]),
         amount: kopecks(operation["amount"]),
         currency: "RUB",
         order_id: order_id(operation["paymentLinkId"])
       }}
    end
  end

  @impl true
  def refund(ref, %{amount: cents, currency: currency}, _key, opts \\ []) do
    with :ok <- taken(currency),
         {:ok, req, _credentials} <- request(opts),
         {:ok, body} <-
           Http.request(
             :tochka,
             req,
             [
               method: :post,
               url: "/acquiring/v1.0/payments/" <> segment(ref) <> "/refund",
               json: %{"Data" => %{amount: amount(cents)}}
             ],
             opts
           ) do
      case body do
        %{"Data" => %{"isRefund" => true, "orderId" => order_id}} when not is_nil(order_id) ->
          {:ok, ref <> "/" <> to_string(order_id)}

        other ->
          {:error, {:tochka, :no_refund, other}}
      end
    end
  end

  @impl true
  def refund_status(refund_ref, opts \\ []) do
    {ref, order_id} = split_refund(refund_ref)

    with {:ok, operation} <- operation(ref, opts) do
      listed? =
        Enum.any?(List.wrap(operation["Order"]), fn entry ->
          entry["type"] == "refund" and to_string(entry["orderId"]) == order_id
        end)

      {:ok, if(listed?, do: :succeeded, else: :pending)}
    end
  end

  @doc "Whether payments carry a receipt (`billing/FR-1960`), which needs the buyer's email."
  @spec receipts?(keyword()) :: boolean()
  def receipts?(opts \\ []), do: vat_type(opts) != nil

  defp receipt(order, opts) do
    case {vat_type(opts), present(Map.get(order, :email))} do
      {nil, _email} ->
        nil

      {_vat, nil} ->
        Logger.warning("Tochka order #{order.id} has no email, so it is sent without a receipt")
        nil

      {vat, email} ->
        %{
          Client: %{email: email},
          Items:
            Enum.map(order.lines, fn line ->
              %{
                name: String.slice(line.name, 0, @item_name_max),
                amount: amount(line.unit_cents),
                quantity: line.quantity,
                vatType: vat
              }
            end)
        }
    end
  end

  defp operation(ref, opts) do
    with {:ok, req, _credentials} <- request(opts),
         {:ok, body} <-
           Http.request(
             :tochka,
             req,
             [
               method: :get,
               url: "/acquiring/v1.0/payments/" <> segment(ref)
             ],
             opts
           ) do
      case body do
        %{"Data" => %{"Operation" => [operation | _]}} when is_map(operation) -> {:ok, operation}
        other -> {:error, {:tochka, :no_operation, other}}
      end
    end
  end

  defp verified(jwt, opts) do
    with [header, claims, signature] <- String.split(jwt, "."),
         {:ok, %{"alg" => "RS256"}} <- decode_segment(header),
         {:ok, signature} <- Base.url_decode64(signature, padding: false),
         {:ok, key} <- public_key(opts),
         true <- :public_key.verify(header <> "." <> claims, :sha256, signature, key),
         {:ok, %{} = claims} <- decode_segment(claims) do
      {:ok, claims}
    else
      _unverified -> :error
    end
  end

  defp decode_segment(segment) do
    with {:ok, json} <- Base.url_decode64(segment, padding: false), do: Jason.decode(json)
  end

  defp public_key(opts) do
    jwk =
      case env(opts)[:webhook_key] do
        %{} = jwk -> jwk
        text when is_binary(text) and text != "" -> Jason.decode!(text)
        _unset -> @tochka_key
      end

    with {:ok, n} <- Base.url_decode64(jwk["n"] || "", padding: false),
         {:ok, e} <- Base.url_decode64(jwk["e"] || "", padding: false) do
      {:ok, {:RSAPublicKey, :binary.decode_unsigned(n), :binary.decode_unsigned(e)}}
    end
  rescue
    Jason.DecodeError -> :error
  end

  defp ours?(claims, opts) do
    case credentials(opts) do
      {_jwt, code} -> to_string(claims["customerCode"]) == code
      nil -> false
    end
  end

  defp link_id(order, key) do
    id = "#{order.id}-#{Map.get(order, :attempt) || 1}"

    if String.length(id) <= @link_id_max,
      do: id,
      else: binary_part(Base.encode16(:crypto.hash(:sha256, key), case: :lower), 0, @link_id_max)
  end

  defp order_id(link_id) when is_binary(link_id) do
    case Regex.run(~r/^(.+)-\d+$/, link_id) do
      [_all, order_id] -> order_id
      nil -> nil
    end
  end

  defp order_id(_link_id), do: nil

  defp purpose(order) do
    names = order |> Map.get(:lines, []) |> Enum.map_join(", ", & &1.name)
    text = if names == "", do: "Order #{order.id}", else: names
    String.slice(text, 0, @purpose_max)
  end

  defp split_refund(refund_ref) do
    case String.split(refund_ref, "/") |> Enum.split(-1) do
      {[_ | _] = ref, [order_id]} -> {Enum.join(ref, "/"), order_id}
      _malformed -> {refund_ref, ""}
    end
  end

  defp taken(currency) do
    currency = Money.normalize(currency || "RUB")
    if currency in currencies(), do: :ok, else: {:error, {:currency, currency}}
  end

  defp amount(cents), do: Jason.Fragment.new(Money.to_decimal_string(cents, "RUB"))

  defp kopecks(value) when is_integer(value), do: value * 100

  defp kopecks(value) when is_float(value),
    do: value |> Decimal.from_float() |> Decimal.to_string(:normal) |> kopecks()

  defp kopecks(value) when is_binary(value) do
    case Money.from_decimal_string(value, "RUB") do
      {:ok, cents} -> cents
      :error -> nil
    end
  end

  defp kopecks(_value), do: nil

  defp status(status) when status in @succeeded, do: :succeeded
  defp status("EXPIRED"), do: :canceled
  defp status("AUTHORIZED"), do: :waiting_for_capture
  defp status(_pending), do: :pending

  defp vat_type(opts) do
    case env(opts)[:vat_type] do
      vat when is_binary(vat) or is_atom(vat) ->
        vat = vat |> to_string() |> String.trim() |> String.downcase()
        if vat in @vat_types, do: vat

      _unset ->
        nil
    end
  end

  defp segment(id), do: URI.encode(id, &URI.char_unreserved?/1)

  defp put_present(map, _key, nil), do: map
  defp put_present(map, key, value), do: Map.put(map, key, value)

  defp request(opts) do
    case credentials(opts) do
      nil ->
        {:error, :not_set_up}

      {jwt, _code} = credentials ->
        mode = if jwt == @sandbox_jwt, do: :test, else: :live

        {:ok,
         [
           base_url: @base_urls[mode],
           auth: {:bearer, jwt},
           connect_options: [timeout: 5_000, transport_opts: [cacerts: cacerts()]]
         ]
         |> Keyword.merge(Config.get(opts, :tochka_req_options, [])), credentials}
    end
  end

  defp cacerts do
    system =
      try do
        Enum.map(:public_key.cacerts_get(), fn {:cert, der, _otp} -> der end)
      rescue
        _no_store -> []
      end

    [@root_der | system]
  end

  defp credentials(opts) do
    config = env(opts)

    case {present(config[:jwt]), present(config[:customer_code])} do
      {jwt, code} when is_binary(jwt) and is_binary(code) -> {jwt, code}
      _unset -> nil
    end
  end

  defp env(opts), do: Config.get(opts, :tochka, [])

  defp present(value) when is_integer(value), do: Integer.to_string(value)

  defp present(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      value -> value
    end
  end

  defp present(_none), do: nil
end
