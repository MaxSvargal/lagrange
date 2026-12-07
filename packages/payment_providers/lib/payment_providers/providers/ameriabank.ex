defmodule PaymentProviders.Providers.AmeriaBank do
  @moduledoc """
  AmeriaBank's vPOS 3.1 REST API as a provider. A payment
  is keyed by an integer `OrderID` from the configured
  `PaymentProviders.OrderNumbers` source, and its `Opaque` names the order.
  The bank sends no notifications: the return page and the reconfirm sweep
  ask it. Credentials go only in the JSON body the protocol requires.

  A ref is `"<m>.<PaymentID>.<expires_unix>"`, `m` the mode (`t` or `l`)
  the payment was started in, which picks the host every later call uses;
  a charge has no page, so its ref is `"<m>.<PaymentID>"`.

  Config: `config :payment_providers, :ameriabank, client_id: ..., username: ...,
  password: ..., mode: "test" | "live", language: "am" | "ru" | "en",
  currencies: "AMD,USD"` (`design/FR-446`; any of AMD, EUR, USD and RUB,
  AMD when unset);
  `unsettled_codes` lists the `RefundPayment` codes for a payment not yet
  settled (none until the bank names them, so they read as errors);
  `bindings: "true"` once the bank enables saved cards for the merchant, and `binding_gone_codes` lists the
  `MakeBindingPayment` codes for a saved card the bank no longer holds.
  `:ameriabank_req_options` is merged into every request, and
  `:app_name` opens the description the bank shows the buyer when it is
  printable ASCII; the bank shows other text as question marks.
  """
  @moduledoc tier: :public

  @behaviour PaymentProviders.Provider

  require Logger

  alias PaymentProviders.{Config, Http, Money}

  @hosts %{test: "servicestest.ameriabank.am", live: "services.ameriabank.am"}
  @soap_hosts %{test: "testpayments.ameriabank.am", live: "payments.ameriabank.am"}
  @soap_path "/Admin/webservice/TransactionsInformationService.svc"
  @soap_action "http://payments.ameriabank.am/ITransactionsInformationService/ITransactionsInformationService/GetTransactionList"
  @soap_cap 5_000_000
  @yerevan_offset 4 * 3600
  @binding_payment_type 6
  @retryable_codes ["0-1", "550", "20", "400", ""]
  @max_order_number 2_147_483_647
  @timeout 1200
  @grace 900
  @description_max 100
  @whole_dram true
  @test_amount 1000
  @void_window 72 * 3600
  @languages ["am", "ru", "en"]
  @codes %{"AMD" => "051", "EUR" => "978", "USD" => "840", "RUB" => "643"}

  @impl true
  def id, do: "ameriabank"

  @impl true
  def name, do: "AmeriaBank"

  @impl true
  def configured?(opts \\ []), do: credentials(opts) != nil and order_numbers() != nil

  @impl true
  def mode(opts \\ []) do
    case env(opts)[:mode] do
      mode when is_binary(mode) or is_atom(mode) ->
        if mode |> to_string() |> String.downcase() == "live", do: :live, else: :test

      _unset ->
        :test
    end
  end

  @impl true
  def currencies(opts \\ []) do
    named =
      case env(opts)[:currencies] do
        list when is_list(list) -> list
        text when is_binary(text) -> String.split(text, ",")
        _unset -> []
      end

    named
    |> Enum.map(&Money.normalize(String.trim(to_string(&1))))
    |> Enum.filter(&Map.has_key?(@codes, &1))
    |> Enum.uniq()
    |> case do
      [] -> ["AMD"]
      taken -> taken
    end
  end

  @impl true
  def secrets, do: ["AMERIABANK_CLIENT_ID", "AMERIABANK_USERNAME", "AMERIABANK_PASSWORD"]

  @impl true
  def credential_fields, do: [:client_id, :username, :password]

  @impl true
  def settings_schema,
    do: [
      mode: [type: {:in, ["test", "live"]}, default: "test"],
      currencies: [type: {:list, {:in, Map.keys(@codes)}}, default: ["AMD"]],
      bindings: [type: :boolean, default: false],
      language: [type: {:in, @languages}, default: "am"]
    ]

  @impl true
  def config(credentials),
    do: [
      ameriabank:
        Enum.map(
          credential_fields() ++ [:mode, :currencies, :bindings, :language],
          &{&1, credentials[&1]}
        ) ++
          Keyword.take(Config.get_env(:ameriabank, []), [:binding_gone_codes, :unsettled_codes])
    ]

  @impl true
  def hosts,
    do:
      (Map.values(@hosts) ++ Map.values(@soap_hosts)) |> Enum.sort() |> Enum.map(&(&1 <> ":443"))

  @impl true
  def recurring?(opts \\ []), do: to_string(env(opts)[:bindings]) == "true"

  @impl true
  def refused_status, do: 200

  @impl true
  def notification(_raw_body, _headers, _ip, _opts \\ []), do: :ignore

  @impl true
  def notifies?, do: false

  @impl true
  def start(order, return_url, key), do: start(order, return_url, key, [])

  @impl true
  def start(order, return_url, key, opts) do
    holder = if Keyword.get(opts, :save_method, false), do: holder_id(key)
    begin(order, return_url, key, holder, opts)
  end

  defp holder_id(key),
    do: "holder-" <> binary_part(Base.encode16(:crypto.hash(:sha256, key), case: :lower), 0, 32)

  defp begin(order, return_url, key, holder, opts) do
    mode = mode(opts)

    with :ok <- taken(order.currency, opts),
         :ok <- payable(order),
         {:ok, credentials} <- credentials_or_error(opts),
         {:ok, number} <- order_number(key),
         {:ok, id} <- init(mode, credentials, order, return_url, number, holder, opts) do
      case foreign(mode, credentials, id, order, opts) do
        nil ->
          {:ok, %{ref: ref(mode, id), redirect: page(mode, id, opts)}}

        opaque ->
          Logger.warning(
            "AmeriaBank order number #{number} already names a paid payment (#{inspect(opaque)}); renumbering"
          )

          with {:ok, number} <- renumbered(key),
               {:ok, id} <- init(mode, credentials, order, return_url, number, holder, opts) do
            if foreign(mode, credentials, id, order, opts) == nil,
              do: {:ok, %{ref: ref(mode, id), redirect: page(mode, id, opts)}},
              else: {:error, :order_number_collision}
          end
      end
    end
  end

  defp payable(%{total_cents: 0}), do: {:error, :nothing_to_pay}

  defp payable(%{total_cents: cents} = order) when @whole_dram and rem(cents, 100) != 0 do
    if Money.normalize(Map.get(order, :currency) || "AMD") == "AMD" do
      Logger.warning("AmeriaBank takes whole dram only; price #{product(order)} in whole dram")

      {:error, :amount_not_accepted}
    else
      :ok
    end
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

  defp init(mode, {client_id, username, password}, order, return_url, number, holder, opts) do
    body = %{
      ClientID: client_id,
      Username: username,
      Password: password,
      Amount: amount(mode, order.total_cents),
      Currency: currency_code(mode, order.currency),
      Description: description(order),
      OrderID: number,
      BackURL: back_url(return_url),
      Opaque: opaque(order),
      Timeout: @timeout
    }

    body = if holder, do: Map.put(body, :CardHolderID, holder), else: body

    case post(mode, "InitPayment", body, opts) do
      {:ok, %{"PaymentID" => id} = answer} when is_binary(id) and id != "" ->
        if code(answer) == "1", do: {:ok, id}, else: {:error, refusal(answer)}

      {:ok, answer} ->
        {:error, refusal(answer)}

      {:error, _reason} = error ->
        error
    end
  end

  defp foreign(mode, {_client_id, username, password}, id, order, opts) do
    case post(
           mode,
           "GetPaymentDetails",
           %{PaymentID: id, Username: username, Password: password},
           opts
         ) do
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
  def payment(ref, opts \\ []) do
    with {:ok, mode, id} <- parse_ref(ref),
         {:ok, {_client_id, username, password}} <- credentials_or_error(opts),
         {:ok, details} <-
           post(
             mode,
             "GetPaymentDetails",
             %{PaymentID: id, Username: username, Password: password},
             opts
           ) do
      {amount, currency} = reported(mode, details)

      {:ok,
       %{
         status: status(details["OrderStatus"], ref),
         amount: amount,
         currency: currency,
         order_id: order_id(details["Opaque"]),
         method: present(details["CardHolderID"]),
         reason: declined(details)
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
  def charge(method, %{amount: amount} = charge, key, opts \\ []) do
    mode = mode(opts)

    order = %{
      id: Map.get(charge, :reference) || key,
      total_cents: amount,
      currency: charge.currency,
      lines: []
    }

    with {:ok, return_url} <- return_url(charge),
         :ok <- taken(charge.currency, opts),
         :ok <- payable(order),
         {:ok, credentials} <- credentials_or_error(opts),
         {:ok, number, taken} <- charge_number(key),
         :none <- earlier(mode, credentials, number, taken, opts) do
      bind(mode, credentials, method, charge, order, return_url, number, key, opts)
    end
  end

  defp return_url(%{return_url: url}) when is_binary(url) and url != "", do: {:ok, url}
  defp return_url(_charge), do: {:error, :return_url_required}

  defp taken(currency, opts) do
    currency = Money.normalize(currency)
    if currency in currencies(opts), do: :ok, else: {:error, {:currency, currency}}
  end

  defp currency_code(:test, _currency), do: @codes["AMD"]
  defp currency_code(:live, currency), do: @codes[Money.normalize(currency)]

  defp charge_number(key) do
    case order_numbers() do
      nil ->
        {:error, :not_set_up}

      source ->
        with {:ok, n, taken} <- source.number(key),
             {:ok, n} <- in_range({:ok, n, taken}),
             do: {:ok, n, taken}
    end
  end

  defp earlier(_mode, _credentials, _number, :new, _opts), do: :none

  defp earlier(mode, credentials, number, {:existing, %DateTime{} = taken_at}, opts) do
    from = DateTime.add(taken_at, -60, :second)
    to = DateTime.add(DateTime.utc_now(), 60, :second)

    case transactions(mode, credentials, from, to, opts) do
      {:ok, rows} ->
        case Enum.find(rows, &(&1["OrderID"] == Integer.to_string(number))) do
          nil ->
            :none

          %{"RespCode" => "00" <> _rest, "PaymentID" => id} when id != "" ->
            {:ok, charge_ref(mode, id)}

          row ->
            {:declined, row["ErrorMessage"] || row["RespCode"] || "declined"}
        end

      {:error, reason} ->
        Logger.warning(
          "AmeriaBank charge #{number} may have been sent before and its transactions could not be read; nothing was charged"
        )

        {:error, reason}
    end
  end

  defp bind(
         mode,
         {client_id, username, password},
         method,
         charge,
         order,
         return_url,
         number,
         key,
         opts
       ) do
    body = %{
      ClientID: client_id,
      Username: username,
      Password: password,
      CardHolderID: method,
      Amount: amount(mode, order.total_cents),
      Currency: currency_code(mode, order.currency),
      Description: description(order, Map.get(charge, :description)),
      OrderID: number,
      BackURL: back_url(return_url),
      PaymentType: @binding_payment_type,
      Opaque: opaque(order)
    }

    case post(mode, "MakeBindingPayment", body, opts) do
      {:ok, answer} ->
        id = answer["PaymentID"]

        cond do
          not blank?(answer["AcsUrl"]) ->
            action(order, return_url, key, method, opts)

          code(answer) in binding_gone_codes(opts) ->
            Logger.warning(
              "AmeriaBank no longer holds saved card #{method}; the subscriber is asked to pay on the bank's page"
            )

            action(order, return_url, key, method, opts)

          code(answer) == "00" and is_binary(id) and id != "" ->
            {:ok, charge_ref(mode, id)}

          code(answer) in ["00" | @retryable_codes] ->
            {:error, refusal(answer)}

          true ->
            {:declined, answer["ResponseMessage"] || code(answer)}
        end

      {:error, _reason} = error ->
        error
    end
  end

  defp action(order, return_url, key, method, opts) do
    case begin(order, return_url, key <> "/action", method, opts) do
      {:ok, %{ref: ref, redirect: page}} -> {:requires_action, ref, page}
      {:error, _reason} = error -> error
    end
  end

  defp binding_gone_codes(opts), do: Enum.map(env(opts)[:binding_gone_codes] || [], &to_string/1)

  defp transactions(mode, {client_id, username, password}, from, to, opts) do
    envelope =
      ~s(<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>) <>
        ~s(<GetTransactionList xmlns="http://payments.ameriabank.am/ITransactionsInformationService">) <>
        ~s(<transclient xmlns:d4p1="payments.ameriabank.am/TransactionClient" ) <>
        ~s(xmlns:i="http://www.w3.org/2001/XMLSchema-instance">) <>
        "<d4p1:ClientID>#{escape(client_id)}</d4p1:ClientID>" <>
        "<d4p1:EndDate>#{yerevan(to)}</d4p1:EndDate>" <>
        "<d4p1:Password>#{escape(password)}</d4p1:Password>" <>
        "<d4p1:StartDate>#{yerevan(from)}</d4p1:StartDate>" <>
        "<d4p1:Username>#{escape(username)}</d4p1:Username>" <>
        "</transclient></GetTransactionList></s:Body></s:Envelope>"

    base =
      [base_url: "https://" <> @soap_hosts[mode], decoders: false]
      |> Keyword.merge(Config.get(opts, :ameriabank_req_options, []))

    call = [
      method: :post,
      url: @soap_path,
      body: envelope,
      headers: [{"content-type", "text/xml; charset=utf-8"}, {"soapaction", @soap_action}]
    ]

    case Http.request(:ameriabank, base, call, Keyword.put(opts, :cap, @soap_cap)) do
      {:error, {:ameriabank, status, body}} when status in 200..299 and is_binary(body) ->
        rows(body)

      {:error, {:ameriabank, status, _body}} ->
        {:error, {:ameriabank, status, nil}}

      {:ok, _map} ->
        {:error, {:ameriabank, :unreadable_transactions}}

      {:error, _reason} = error ->
        error
    end
  end

  defp yerevan(%DateTime{} = at),
    do: at |> DateTime.add(@yerevan_offset, :second) |> Calendar.strftime("%Y/%m/%d %H:%M")

  defp escape(value) do
    value
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
    |> String.replace("'", "&apos;")
  end

  @fields ~w(OrderID PaymentID RespCode ErrorMessage)

  defp rows(xml) do
    options = [
      :disallow_entities,
      :skip_external_dtd,
      external_entities: :none,
      event_fun: &row_event/3,
      event_state: {[], nil, nil}
    ]

    case :xmerl_sax_parser.stream(xml, options) do
      {:ok, {rows, nil, nil}, _rest} when is_list(rows) -> {:ok, rows}
      _refused -> {:error, {:ameriabank, :unreadable_transactions}}
    end
  catch
    _kind, _reason -> {:error, {:ameriabank, :unreadable_transactions}}
  end

  defp row_event(_event, _location, {:refused, _reason} = state), do: state
  defp row_event({:startDTD, _name, _public, _system}, _location, _state), do: {:refused, :dtd}

  defp row_event(
         {:startElement, _uri, ~c"PaymentFields", _qname, _attrs},
         _location,
         {rows, nil, nil}
       ),
       do: {rows, %{}, nil}

  defp row_event({:startElement, _uri, name, _qname, _attrs}, _location, {rows, %{} = row, nil}) do
    field = List.to_string(name)
    if field in @fields, do: {rows, row, {field, []}}, else: {rows, row, nil}
  end

  defp row_event({:characters, chars}, _location, {rows, row, {field, acc}}),
    do: {rows, row, {field, [acc | chars]}}

  defp row_event(
         {:endElement, _uri, ~c"PaymentFields", _qname},
         _location,
         {rows, %{} = row, _field}
       ),
       do: {rows ++ [row], nil, nil}

  defp row_event({:endElement, _uri, _name, _qname}, _location, {rows, row, {field, acc}}),
    do: {rows, Map.put(row, field, acc |> IO.chardata_to_string() |> String.trim()), nil}

  defp row_event(_event, _location, state), do: state

  @impl true
  def refund(ref, %{amount: amount} = money, _key, opts \\ []) do
    refunded = Map.get(money, :refunded, 0)

    with {:ok, mode, id} <- parse_ref(ref),
         {:ok, credentials} <- credentials_or_error(opts),
         {:ok, details} <- details(mode, credentials, id, opts),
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
            done,
            opts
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
  def refund_status(refund_ref, opts \\ []) do
    with [_ref, m, id, target] <-
           Regex.run(~r{^([tl])\.([^/]+)/(void|\d+)$}, to_string(refund_ref)),
         {:ok, credentials} <- credentials_or_error(opts),
         mode = if(m == "t", do: :test, else: :live),
         {:ok, details} <- details(mode, credentials, id, opts) do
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

  defp details(mode, {_client_id, username, password}, id, opts),
    do:
      post(
        mode,
        "GetPaymentDetails",
        %{PaymentID: id, Username: username, Password: password},
        opts
      )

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

  defp send_refund(_mode, _credentials, _id, _ref, 0, _refunded, _amount, _details, done, _opts),
    do: {:ok, done}

  defp send_refund(mode, credentials, id, ref, step, refunded, amount, details, done, opts) do
    {_client_id, username, password} = credentials

    answer =
      post(
        mode,
        "RefundPayment",
        %{
          PaymentID: id,
          Username: username,
          Password: password,
          Amount: Jason.Fragment.new(Money.to_decimal_string(step, "AMD"))
        },
        opts
      )

    case answer do
      {:ok, answer} ->
        cond do
          code(answer) == "00" ->
            {:ok, done}

          code(answer) in unsettled_codes(opts) and refunded == 0 and
            whole?(mode, details, amount) and
              voidable?(ref) ->
            void(mode, credentials, id, opts)

          code(answer) in unsettled_codes(opts) ->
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

  defp void(mode, {_client_id, username, password}, id, opts) do
    case post(
           mode,
           "CancelPayment",
           %{PaymentID: id, Username: username, Password: password},
           opts
         ) do
      {:ok, answer} ->
        if code(answer) == "00",
          do: {:ok, "#{letter(mode)}.#{id}/void"},
          else: {:error, refusal(answer)}

      {:error, _reason} = error ->
        error
    end
  end

  defp unsettled_codes(opts), do: Enum.map(env(opts)[:unsettled_codes] || [], &to_string/1)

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

  defp description(order, text \\ nil) do
    id = String.slice(to_string(order.id), 0, 8)

    text =
      case {text, Config.get_env(:app_name)} do
        {text, _name} when is_binary(text) and text != "" -> text
        {_none, name} when is_binary(name) and name != "" -> name <> " order " <> id
        _unset -> "Order " <> id
      end

    if text =~ ~r/\A[ -~]+\z/, do: String.slice(text, 0, @description_max), else: "Order " <> id
  end

  defp back_url(url) do
    cond do
      not String.contains?(url, "?") -> url
      String.ends_with?(url, ["?", "&"]) -> url
      true -> url <> "&"
    end
  end

  defp opaque(order),
    do:
      Jason.encode!(%{
        v: 1,
        o: to_string(order.id),
        a: order.total_cents,
        c: Money.normalize(order.currency)
      })

  defp ref(mode, id) do
    expires = DateTime.utc_now() |> DateTime.add(@timeout + @grace, :second) |> DateTime.to_unix()
    "#{letter(mode)}.#{id}.#{expires}"
  end

  defp charge_ref(mode, id), do: "#{letter(mode)}.#{id}"

  defp page(mode, id, opts),
    do:
      "https://#{@hosts[mode]}/VPOS/Payments/Pay?" <>
        URI.encode_query(id: id, lang: language(opts))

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

  defp declined(%{"OrderStatus" => status} = details) when status in ["6", 6],
    do: present(details["Description"])

  defp declined(_details), do: nil

  defp currency(code) when code in ["051", 51, "AMD", "amd"], do: "AMD"

  defp currency(code) when is_binary(code) and code != "" do
    Enum.find_value(@codes, code, fn {currency, numeric} -> if numeric == code, do: currency end)
  end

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

  defp post(mode, operation, body, opts) do
    base =
      [base_url: "https://" <> @hosts[mode], decoders: [json: &decode/1]]
      |> Keyword.merge(Config.get(opts, :ameriabank_req_options, []))

    case Http.request(
           :ameriabank,
           base,
           [method: :post, url: "/VPOS/api/VPOS/" <> operation, json: body],
           opts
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

  defp language(opts) do
    case env(opts)[:language] do
      language when language in @languages -> language
      _default -> "am"
    end
  end

  defp credentials_or_error(opts) do
    case credentials(opts) do
      nil -> {:error, :not_set_up}
      credentials -> {:ok, credentials}
    end
  end

  defp credentials(opts) do
    config = env(opts)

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

  defp env(opts), do: Config.get(opts, :ameriabank, [])

  defp present(value) when is_integer(value), do: Integer.to_string(value)
  defp present(value) when is_binary(value) and value != "", do: value
  defp present(_none), do: nil
end
