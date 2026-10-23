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

    with {:ok, {client_id, username, password}} <- credentials_or_error(),
         {:ok, number} <- order_number(key) do
      body = %{
        ClientID: client_id,
        Username: username,
        Password: password,
        Amount: amount(order.total_cents),
        Currency: "051",
        Description: description(order),
        OrderID: number,
        BackURL: back_url(return_url),
        Opaque: opaque(order),
        Timeout: @timeout
      }

      case post(mode, "InitPayment", body) do
        {:ok, %{"PaymentID" => id} = answer} when is_binary(id) and id != "" ->
          if code(answer) == "1",
            do: {:ok, %{ref: ref(mode, id), redirect: page(mode, id)}},
            else: {:error, refusal(answer)}

        {:ok, answer} ->
          {:error, refusal(answer)}

        {:error, _reason} = error ->
          error
      end
    end
  end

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
      currency = currency(details["Currency"])

      {:ok,
       %{
         status: status(details["OrderStatus"], ref),
         amount: minor(details["Amount"], currency),
         currency: currency,
         order_id: order_id(details["Opaque"])
       }}
    end
  end

  @impl true
  def refund(_ref, _money, _key), do: {:error, :not_supported}

  @impl true
  def refund_status(_refund_ref), do: {:error, :not_supported}

  defp order_number(key) do
    case order_numbers() do
      nil ->
        {:error, :not_set_up}

      source ->
        case source.number(key) do
          {:ok, n, _taken} when is_integer(n) and n >= 1 and n <= @max_order_number -> {:ok, n}
          {:ok, n, _taken} -> {:error, {:order_number_out_of_range, n}}
          {:error, _reason} = error -> error
        end
    end
  end

  defp amount(cents), do: Jason.Fragment.new(Money.to_decimal_string(cents, "AMD"))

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

  defp letter(:test), do: "t"
  defp letter(:live), do: "l"

  defp status(order_status, ref) do
    case to_string(order_status) do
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
