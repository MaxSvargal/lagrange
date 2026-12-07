defmodule PaymentProviders.Test.AmeriaBankStub do
  @moduledoc """
  AmeriaBank's vPOS REST API and its `GetTransactionList` SOAP service as
  a `Req.Test` stub named after this module, for tests.

  Started under the test's supervisor. A payment is empty (`OrderStatus` "0") until `settle/2` merges fields into
  its details; `preset/1` queues fields for the payments the next
  `InitPayment`s create. `fail/1` makes every later request answer that
  HTTP status. `binding/1` queues the answer of the next
  `MakeBindingPayment`; a successful one is paid at once and listed by
  `GetTransactionList` at its time in Yerevan, which `soap/1` replaces with
  an HTTP status or a raw body.
  Every request is kept, oldest first, in `calls/0`, with its host and raw
  body.
  """

  @name __MODULE__

  def start do
    ExUnit.Callbacks.start_supervised!(%{
      id: @name,
      start:
        {Agent, :start_link,
         [
           fn ->
             %{
               calls: [],
               payments: %{},
               next: 1,
               fail: nil,
               presets: [],
               refund_code: "00",
               drop: nil,
               bindings: [],
               transactions: [],
               soap: nil
             }
           end,
           [name: @name]
         ]}
    })

    Req.Test.stub(@name, &answer/1)

    PaymentProviders.TestConfig.with_config(:payment_providers,
      ameriabank_req_options: [plug: {Req.Test, @name}]
    )
  end

  def calls, do: Agent.get(@name, &Enum.reverse(&1.calls))

  def calls(operation), do: Enum.filter(calls(), &(&1.path == "/VPOS/api/VPOS/" <> operation))

  def settle(id, fields),
    do:
      Agent.update(
        @name,
        &update_in(&1, [:payments, id], fn details -> Map.merge(details, fields) end)
      )

  def fail(status), do: Agent.update(@name, &%{&1 | fail: status})

  def preset(fields), do: Agent.update(@name, &%{&1 | presets: &1.presets ++ [fields]})

  def reset, do: Agent.update(@name, &%{&1 | calls: [], payments: %{}})

  def refund_code(code), do: Agent.update(@name, &%{&1 | refund_code: code})

  def drop_after(operation), do: Agent.update(@name, &%{&1 | drop: operation})

  def binding(fields), do: Agent.update(@name, &%{&1 | bindings: &1.bindings ++ [fields]})

  def soap(answer), do: Agent.update(@name, &%{&1 | soap: answer})

  def payment(id), do: Agent.get(@name, & &1.payments[id])

  @soap_path "/Admin/webservice/TransactionsInformationService.svc"

  defp answer(conn) do
    {:ok, raw, conn} = Plug.Conn.read_body(conn)

    body =
      if conn.request_path == @soap_path, do: raw, else: Jason.decode!(raw, floats: :decimals)

    call = %{host: conn.host, path: conn.request_path, raw: raw, body: body}
    Agent.update(@name, &%{&1 | calls: [call | &1.calls]})

    case Agent.get(@name, & &1.fail) do
      nil ->
        route(conn, conn.request_path, body)

      status ->
        conn
        |> Plug.Conn.put_status(status)
        |> Req.Test.json(%{"Message" => "error"})
    end
  end

  defp route(conn, "/VPOS/api/VPOS/InitPayment", body) do
    id =
      Agent.get_and_update(@name, fn state ->
        id = "f1a2b3c4-0000-4000-8000-#{String.pad_leading(to_string(state.next), 12, "0")}"

        details = %{
          "Amount" => body["Amount"],
          "Currency" => body["Currency"],
          "OrderID" => to_string(body["OrderID"]),
          "OrderStatus" => "0",
          "Opaque" => body["Opaque"],
          "Description" => body["Description"],
          "ResponseCode" => "00"
        }

        {preset, presets} = List.pop_at(state.presets, 0, %{})
        details = Map.merge(details, preset)

        {id,
         %{
           state
           | payments: Map.put(state.payments, id, details),
             next: state.next + 1,
             presets: presets
         }}
      end)

    Req.Test.json(conn, %{"PaymentID" => id, "ResponseCode" => 1, "ResponseMessage" => "OK"})
  end

  defp route(conn, "/VPOS/api/VPOS/GetPaymentDetails", %{"PaymentID" => id}) do
    case Agent.get(@name, & &1.payments[id]) do
      nil -> Req.Test.json(conn, %{"ResponseCode" => "0-100", "OrderStatus" => nil})
      details -> Req.Test.json(conn, Map.new(details, &number/1))
    end
  end

  defp route(conn, "/VPOS/api/VPOS/RefundPayment", %{"PaymentID" => id, "Amount" => amount}) do
    case Agent.get(@name, & &1.refund_code) do
      "00" ->
        settle(id, %{"RefundedAmount" => Decimal.add(refunded(id), amount)})
        dropped(conn, "RefundPayment", %{"ResponseCode" => "00", "ResponseMessage" => "OK"})

      code ->
        Req.Test.json(conn, %{"ResponseCode" => code, "ResponseMessage" => "Refused"})
    end
  end

  defp route(conn, "/VPOS/api/VPOS/CancelPayment", %{"PaymentID" => id}) do
    settle(id, %{"OrderStatus" => "3"})
    Req.Test.json(conn, %{"ResponseCode" => "00", "ResponseMessage" => "OK"})
  end

  defp route(conn, "/VPOS/api/VPOS/MakeBindingPayment", body) do
    answer =
      Agent.get_and_update(@name, fn state ->
        {preset, bindings} = List.pop_at(state.bindings, 0, %{})
        {preset, %{state | bindings: bindings}}
      end)

    code = Map.get(answer, "ResponseCode", "00")

    cond do
      Map.has_key?(answer, "AcsUrl") ->
        Req.Test.json(conn, Map.merge(%{"ResponseCode" => "00", "PaymentID" => ""}, answer))

      code == "00" ->
        id = paid_binding(body)
        transaction(body["OrderID"], id, "00 : Payment Successfully Completed")

        dropped(conn, "MakeBindingPayment", %{
          "ResponseCode" => "00",
          "PaymentID" => id,
          "OrderStatus" => "2"
        })

      true ->
        transaction(
          body["OrderID"],
          "",
          code <> " : " <> Map.get(answer, "ResponseMessage", "Declined")
        )

        Req.Test.json(conn, %{
          "ResponseCode" => code,
          "ResponseMessage" => Map.get(answer, "ResponseMessage", "Declined")
        })
    end
  end

  defp route(conn, @soap_path, raw) do
    case Agent.get(@name, & &1.soap) do
      status when is_integer(status) ->
        conn |> Plug.Conn.put_status(status) |> Plug.Conn.send_resp(status, "<fault/>")

      xml when is_binary(xml) ->
        conn |> Plug.Conn.put_resp_content_type("text/xml") |> Plug.Conn.send_resp(200, xml)

      nil ->
        from = date(raw, "StartDate")
        to = date(raw, "EndDate")

        rows =
          for row <- Agent.get(@name, &Enum.reverse(&1.transactions)),
              NaiveDateTime.compare(row.at, from) != :lt and
                NaiveDateTime.compare(row.at, to) != :gt,
              do: fields(row)

        conn
        |> Plug.Conn.put_resp_content_type("text/xml")
        |> Plug.Conn.send_resp(200, envelope(Enum.join(rows)))
    end
  end

  defp route(conn, _path, _body),
    do: conn |> Plug.Conn.put_status(404) |> Req.Test.json(%{"Message" => "not found"})

  defp paid_binding(body) do
    Agent.get_and_update(@name, fn state ->
      id = "b1a2b3c4-0000-4000-8000-#{String.pad_leading(to_string(state.next), 12, "0")}"

      details = %{
        "Amount" => body["Amount"],
        "Currency" => body["Currency"],
        "OrderID" => to_string(body["OrderID"]),
        "OrderStatus" => "2",
        "Opaque" => body["Opaque"],
        "Description" => body["Description"],
        "CardHolderID" => body["CardHolderID"],
        "ResponseCode" => "00"
      }

      {id, %{state | payments: Map.put(state.payments, id, details), next: state.next + 1}}
    end)
  end

  defp transaction(order_id, payment_id, code) do
    at = NaiveDateTime.utc_now() |> NaiveDateTime.add(4 * 3600) |> NaiveDateTime.truncate(:second)
    row = %{order_id: to_string(order_id), payment_id: payment_id, code: code, at: at}
    Agent.update(@name, &%{&1 | transactions: [row | &1.transactions]})
  end

  defp date(raw, field) do
    [_all, value] = Regex.run(~r{<d4p1:#{field}>([^<]+)</d4p1:#{field}>}, raw)
    [date, time] = String.split(value, " ")
    NaiveDateTime.from_iso8601!(String.replace(date, "/", "-") <> "T" <> time <> ":00")
  end

  defp fields(row) do
    "<a:PaymentFields><a:Amount>10.00</a:Amount><a:Currency>051</a:Currency>" <>
      "<a:ErrorMessage i:nil=\"true\" /><a:OrderID>#{row.order_id}</a:OrderID>" <>
      "<a:PaymentID>#{row.payment_id}</a:PaymentID><a:PaymentType>6</a:PaymentType>" <>
      "<a:RespCode>#{row.code}</a:RespCode></a:PaymentFields>"
  end

  def envelope(rows) do
    ~s(<s:Envelope xmlns:s="urn:soap-envelope"><s:Header /><s:Body>) <>
      ~s(<GetTransactionListResponse xmlns="urn:ITransactionsInformationService">) <>
      ~s(<GetTransactionListResult xmlns:a="payments.ameriabank.am/TransactionFields" ) <>
      ~s(xmlns:i="urn:XMLSchema-instance">) <>
      rows <> "</GetTransactionListResult></GetTransactionListResponse></s:Body></s:Envelope>"
  end

  defp refunded(id) do
    case Agent.get(@name, & &1.payments[id]["RefundedAmount"]) do
      %Decimal{} = amount -> amount
      _none -> Decimal.new(0)
    end
  end

  defp dropped(conn, operation, answer) do
    if Agent.get_and_update(@name, &{&1.drop == operation, %{&1 | drop: nil}}),
      do: Req.Test.transport_error(conn, :closed),
      else: Req.Test.json(conn, answer)
  end

  defp number({field, %Decimal{} = value}),
    do: {field, Jason.Fragment.new(Decimal.to_string(value, :normal))}

  defp number(pair), do: pair
end
