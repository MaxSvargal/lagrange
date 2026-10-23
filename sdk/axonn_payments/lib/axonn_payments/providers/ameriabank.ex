defmodule AxonnPayments.Providers.AmeriaBank do
  @moduledoc """
  AmeriaBank's vPOS 3.1 REST API as a provider (`design/FR-433`). A payment
  is keyed by an integer `OrderID` from the configured
  `AxonnPayments.OrderNumbers` source, and its `Opaque` names the order.
  The bank sends no notifications: the return page and the reconfirm sweep
  ask it. Credentials go only in the JSON body the protocol requires.

  A ref is `"<m>.<PaymentID>.<expires_unix>"`, `m` the mode (`t` or `l`)
  the payment was started in, which picks the host every later call uses.

  Config: `config :axonn_payments, :ameriabank, client_id: ..., username: ...,
  password: ..., mode: "test" | "live", language: "am" | "ru" | "en"`;
  `unsettled_codes` lists the `RefundPayment` codes for a payment not yet
  settled (none until the bank names them, so they read as errors).
  `:ameriabank_req_options` is merged into every request, and
  `:app_name` opens the description the bank shows the buyer.
  """

  @behaviour AxonnPayments.Provider

  require Logger

  alias AxonnPayments.{Config, Http, Money}

  @hosts %{test: "servicestest.ameriabank.am", live: "services.ameriabank.am"}
  @max_order_number 2_147_483_647
  @timeout 1200
  @grace 900
  @description_max 125
  @whole_dram true
  @test_amount 1000
  @void_window 72 * 3600
  @languages ["am", "ru", "en"]

  @impl true
  def id, do: "ameriabank"

  @impl true
  def name, do: "AmeriaBank"

  @impl true
  def configured?, do: credentials() != nil and order_numbers() != nil

  @impl true
  def mode do
    case config()[:mode] do
      mode when is_binary(mode) or is_atom(mode) ->
        if mode |> to_string() |> String.downcase() == "live", do: :live, else: :test

      _unset ->
        :test
    end
  end

  @impl true
  def currencies, do: ["AMD"]

  @impl true
  def secrets, do: ["AMERIABANK_CLIENT_ID", "AMERIABANK_USERNAME", "AMERIABANK_PASSWORD"]

  @impl true
  def hosts, do: @hosts |> Map.values() |> Enum.sort() |> Enum.map(&(&1 <> ":443"))

  @impl true
  def refused_status, do: 200

  @impl true
  def notification(_raw_body, _headers, _ip), do: :ignore

  @impl true
  def start(order, return_url, key) do
    mode = mode()

    with :ok <- payable(order),
         {:ok, credentials} <- credentials_or_error(),
         {:ok, number} <- order_number(key),
         {:ok, id} <- init(mode, credentials, order, return_url, number) do
      case foreign(mode, credentials, id, order) do
        nil ->
          {:ok, %{ref: ref(mode, id), redirect: page(mode, id)}}

        opaque ->
          Logger.warning(
            "AmeriaBank order number #{number} already names a paid payment (#{inspect(opaque)}); renumbering"
          )

          with {:ok, number} <- renumbered(key),
               {:ok, id} <- init(mode, credentials, order, return_url, number) do
            if foreign(mode, credentials, id, order) == nil,
              do: {:ok, %{ref: ref(mode, id), redirect: page(mode, id)}},
              else: {:error, :order_number_collision}
          end
      end
    end
  end

  defp payable(%{total_cents: 0}), do: {:error, :nothing_to_pay}

  defp payable(%{total_cents: cents} = order) when @whole_dram and rem(cents, 100) != 0 do
    Logger.warning("AmeriaBank takes whole dram only; price #{product(order)} in whole dram")

    {:error, :amount_not_accepted}
  end

  defp payable(_order), do: :ok

  defp product(order) do
    case for(
           %{name: name, unit_cents: cents} <- Map.get(order, :lines, []),
           rem(cents, 100) != 0,
           do: name
         ) do
      [] -> "order #{order.id}"
      names -> Enum.join(names, ", ")
    end
  end

  defp init(mode, {client_id, username, password}, order, return_url, number) do
    body = %{
      ClientID: client_id,
      Username: username,
      Password: password,
      Amount: amount(mode, order.total_cents),
      Currency: "051",
      Description: description(order),
      OrderID: number,
      BackURL: back_url(return_url),
      Opaque: opaque(order),
      Timeout: @timeout
    }

    case post(mode, "InitPayment", body) do
      {:ok, %{"PaymentID" => id} = answer} when is_binary(id) and id != "" ->
        if code(answer) == "1", do: {:ok, id}, else: {:error, refusal(answer)}

      {:ok, answer} ->
        {:error, refusal(answer)}

      {:error, _reason} = error ->
        error
    end
  end

  defp foreign(mode, {_client_id, username, password}, id, order) do
    case post(mode, "GetPaymentDetails", %{PaymentID: id, Username: username, Password: password}) do
      {:ok, details} ->
        opaque = details["Opaque"]

        if empty?(details) or order_id(opaque) == to_string(order.id), do: nil, else: opaque || ""

      {:error, _unreachable} ->
        nil
    end
  end

  defp empty?(details),
    do: blank?(details["Opaque"]) and to_string(details["OrderStatus"]) in ["", "0"]

  defp blank?(value), do: value in [nil, ""]

  @impl true
  def payment(ref) do
    with {:ok, mode, id} <- parse_ref(ref),
         {:ok, {_client_id, username, password}} <- credentials_or_error(),
         {:ok, details} <-
           post(mode, "GetPaymentDetails", %{
             PaymentID: id,
             Username: username,
             Password: password
           }) do
      {amount, currency} = reported(mode, details)

      {:ok,
       %{
         status: status(details["OrderStatus"], ref),
         amount: amount,
         currency: currency,
         order_id: order_id(details["Opaque"])
       }}
    end
  end

  defp reported(mode, details) do
    currency = currency(details["Currency"])
    amount = minor(details["Amount"], currency)

    with :test <- mode,
         {@test_amount, "AMD"} <- {amount, currency},
         {:ok, %{"v" => 1, "o" => o, "a" => a, "c" => c}}
         when is_binary(o) and is_integer(a) and is_binary(c) <-
           Jason.decode(details["Opaque"] || "") do
      {a, c}
    else
      _bank -> {amount, currency}
    end
  end

  @impl true
  def refund(ref, %{amount: amount} = money, _key) do
    refunded = Map.get(money, :refunded, 0)

    with {:ok, mode, id} <- parse_ref(ref),
         {:ok, credentials} <- credentials_or_error(),
         {:ok, details} <- details(mode, credentials, id),
         {:ok, before, target} <- bank_refund(mode, details, refunded, amount) do
      done = "#{letter(mode)}.#{id}/#{target}"

      case minor(details["RefundedAmount"], "AMD") || 0 do
        ^target ->
          {:ok, done}

        ^before ->
          send_refund(
            mode,
            credentials,
            id,
            ref,
            target - before,
            refunded,
            amount,
            details,
            done
          )

        total ->
          Logger.error(
            "AmeriaBank payment #{id} shows #{total} refunded, not the #{before} refunded here; " <>
              "a refund was made elsewhere, so nothing was sent"
          )

          {:error, {:refunded_elsewhere, total}}
      end
    end
  end

  @impl true
  def refund_status(refund_ref) do
    with [_ref, m, id, target] <-
           Regex.run(~r{^([tl])\.([^/]+)/(void|\d+)$}, to_string(refund_ref)),
         {:ok, credentials} <- credentials_or_error(),
         mode = if(m == "t", do: :test, else: :live),
         {:ok, details} <- details(mode, credentials, id) do
      done? =
        case target do
          "void" -> to_string(details["OrderStatus"]) == "3"
          target -> (minor(details["RefundedAmount"], "AMD") || 0) >= String.to_integer(target)
        end

      {:ok, if(done?, do: :succeeded, else: :pending)}
    else
      nil -> {:error, {:ameriabank, :bad_ref}}
      {:error, _reason} = error -> error
    end
  end

  defp details(mode, {_client_id, username, password}, id),
    do: post(mode, "GetPaymentDetails", %{PaymentID: id, Username: username, Password: password})

  defp bank_refund(:live, _details, refunded, amount), do: {:ok, refunded, refunded + amount}

  defp bank_refund(:test, details, refunded, amount) do
    case Jason.decode(details["Opaque"] || "") do
      {:ok, %{"v" => 1, "a" => total}} when is_integer(total) and total > 0 ->
        scale = &div(@test_amount * &1, total)
        {:ok, scale.(refunded), scale.(refunded + amount)}

      _foreign ->
        {:error, {:ameriabank, :no_order_total}}
    end
  end

  defp send_refund(_mode, _credentials, _id, _ref, 0, _refunded, _amount, _details, done),
    do: {:ok, done}

  defp send_refund(mode, credentials, id, ref, step, refunded, amount, details, done) do
    {_client_id, username, password} = credentials

    answer =
      post(mode, "RefundPayment", %{
        PaymentID: id,
        Username: username,
        Password: password,
        Amount: Jason.Fragment.new(Money.to_decimal_string(step, "AMD"))
      })

    case answer do
      {:ok, answer} ->
        cond do
          code(answer) == "00" ->
            {:ok, done}

          code(answer) in unsettled_codes() and refunded == 0 and whole?(mode, details, amount) and
              voidable?(ref) ->
            void(mode, credentials, id)

          code(answer) in unsettled_codes() ->
            {:error, :awaiting_settlement}

          true ->
            {:error, refusal(answer)}
        end

      {:error, _reason} = error ->
        error
    end
  end

  defp whole?(mode, details, amount) do
    {total, _currency} = reported(mode, details)
    total == amount
  end

  defp voidable?(ref) do
    case Regex.run(~r/\.(\d+)$/, ref) do
      [_suffix, expires] ->
        started = String.to_integer(expires) - @timeout - @grace
        DateTime.to_unix(DateTime.utc_now()) - started < @void_window

      nil ->
        false
    end
  end

  defp void(mode, {_client_id, username, password}, id) do
    case post(mode, "CancelPayment", %{PaymentID: id, Username: username, Password: password}) do
      {:ok, answer} ->
        if code(answer) == "00",
          do: {:ok, "#{letter(mode)}.#{id}/void"},
          else: {:error, refusal(answer)}

      {:error, _reason} = error ->
        error
    end
  end

  defp unsettled_codes, do: Enum.map(config()[:unsettled_codes] || [], &to_string/1)

  defp order_number(key) do
    case order_numbers() do
      nil ->
        {:error, :not_set_up}

      source ->
        case source.number(key) do
          {:ok, _n, {:existing, %DateTime{} = taken_at}} = taken ->
            if DateTime.diff(DateTime.utc_now(), taken_at) > @timeout,
              do: renumbered(key),
              else: in_range(taken)

          taken ->
            in_range(taken)
        end
    end
  end

  defp renumbered(key) do
    case order_numbers().renumber(key) do
      {:ok, n} -> in_range({:ok, n, :new})
      {:error, _reason} = error -> error
    end
  end

  defp in_range({:ok, n, _taken}) when is_integer(n) and n >= 1 and n <= @max_order_number,
    do: {:ok, n}

  defp in_range({:ok, n, _taken}), do: {:error, {:order_number_out_of_range, n}}
  defp in_range({:error, _reason} = error), do: error

  defp amount(:test, _cents), do: Jason.Fragment.new(Money.to_decimal_string(@test_amount, "AMD"))
  defp amount(:live, cents), do: Jason.Fragment.new(Money.to_decimal_string(cents, "AMD"))

  defp description(order) do
    prefix =
      case Config.get_env(:app_name) do
        name when is_binary(name) and name != "" -> name <> " order "
        _unset -> "Order "
      end

    String.slice(prefix <> String.slice(to_string(order.id), 0, 8), 0, @description_max)
  end

  defp back_url(url) do
    cond do
      not String.contains?(url, "?") -> url
      String.ends_with?(url, ["?", "&"]) -> url
      true -> url <> "&"
    end
  end

  defp opaque(order),
    do: Jason.encode!(%{v: 1, o: to_string(order.id), a: order.total_cents, c: "AMD"})

  defp ref(mode, id) do
    expires = DateTime.utc_now() |> DateTime.add(@timeout + @grace, :second) |> DateTime.to_unix()
    "#{letter(mode)}.#{id}.#{expires}"
  end

  defp page(mode, id),
    do: "https://#{@hosts[mode]}/VPOS/Payments/Pay?" <> URI.encode_query(id: id, lang: language())

  defp parse_ref(ref) do
    case Regex.run(~r/^([tl])\.(.+?)(?:\.\d+)?$/, to_string(ref)) do
      [_ref, "t", id] -> {:ok, :test, id}
      [_ref, "l", id] -> {:ok, :live, id}
      nil -> {:error, {:ameriabank, :bad_ref}}
    end
  end

  defp expired?(ref) do
    case Regex.run(~r/\.(\d+)$/, ref) do
      [_suffix, expires] -> String.to_integer(expires) < DateTime.to_unix(DateTime.utc_now())
      nil -> false
    end
  end

  defp letter(:test), do: "t"
  defp letter(:live), do: "l"

  defp status(order_status, ref) do
    case to_string(order_status) do
      code when code in ["", "0"] ->
        if expired?(ref), do: :canceled, else: :pending

      "2" ->
        :succeeded

      "1" ->
        Logger.warning(
          "AmeriaBank payment #{ref} is preauthorized and waits for capture; ask AmeriaBank for single-stage payments"
        )

        :waiting_for_capture

      code when code in ["3", "4", "6"] ->
        :canceled

      _pending ->
        :pending
    end
  end

  defp currency(code) when code in ["051", 51, "AMD", "amd"], do: "AMD"
  defp currency(code) when is_binary(code) and code != "", do: code
  defp currency(_none), do: nil

  defp minor(_value, nil), do: nil

  defp minor(%Decimal{} = value, currency),
    do: from_string(Decimal.to_string(value, :normal), currency)

  defp minor(value, currency) when is_integer(value),
    do: from_string(Integer.to_string(value), currency)

  defp minor(value, currency) when is_binary(value), do: from_string(value, currency)
  defp minor(_value, _currency), do: nil

  defp from_string(value, currency) do
    case Money.from_decimal_string(value, currency) do
      {:ok, minor} -> minor
      :error -> nil
    end
  end

  defp order_id(opaque) when is_binary(opaque) do
    case Jason.decode(opaque) do
      {:ok, %{"v" => 1, "o" => order_id}} when is_binary(order_id) -> order_id
      _other -> "foreign"
    end
  end

  defp order_id(_opaque), do: "foreign"

  defp code(answer), do: to_string(answer["ResponseCode"])

  defp refusal(answer), do: {:ameriabank, answer["ResponseCode"], answer["ResponseMessage"]}

  defp post(mode, operation, body) do
    base =
      [base_url: "https://" <> @hosts[mode], decoders: [json: &decode/1]]
      |> Keyword.merge(Config.get_env(:ameriabank_req_options, []))

    case Http.request(:ameriabank, base,
           method: :post,
           url: "/VPOS/api/VPOS/" <> operation,
           json: body
         ) do
      {:error, {:ameriabank, status, body}} ->
        if status in [401, 403],
          do:
            Logger.error(
              "AmeriaBank rejected the credentials at #{@hosts[mode]}; check AMERIABANK_MODE"
            )

        {:error, {:ameriabank, status, if(body == :too_large, do: :too_large)}}

      answer ->
        answer
    end
  end

  defp decode(body), do: Jason.decode(body, floats: :decimals)

  defp language do
    case config()[:language] do
      language when language in @languages -> language
      _default -> "am"
    end
  end

  defp credentials_or_error do
    case credentials() do
      nil -> {:error, :not_set_up}
      credentials -> {:ok, credentials}
    end
  end

  defp credentials do
    config = config()

    case {present(config[:client_id]), present(config[:username]), present(config[:password])} do
      {client_id, username, password}
      when is_binary(client_id) and is_binary(username) and is_binary(password) ->
        {client_id, username, password}

      _unset ->
        nil
    end
  end

  defp order_numbers do
    case Config.get_env(:order_numbers) do
      source when is_atom(source) and source != nil -> source
      _unset -> nil
    end
  end

  defp config, do: Config.get_env(:ameriabank, [])

  defp present(value) when is_integer(value), do: Integer.to_string(value)
  defp present(value) when is_binary(value) and value != "", do: value
  defp present(_none), do: nil
end
