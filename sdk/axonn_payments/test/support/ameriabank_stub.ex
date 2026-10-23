defmodule AxonnPayments.Test.AmeriaBankStub do
  @moduledoc """
  AmeriaBank's vPOS REST API (`InitPayment`, `GetPaymentDetails`) as a
  `Req.Test` stub named after this module, for tests.

  Started under the test's supervisor. A payment is empty (`OrderStatus` "0") until `settle/2` merges fields into
  its details; `preset/1` queues fields for the payments the next
  `InitPayment`s create. `fail/1` makes every later request answer that
  HTTP status.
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
               drop: nil
             }
           end,
           [name: @name]
         ]}
    })

    Req.Test.stub(@name, &answer/1)

    AxonnTestKit.Config.with_config(:axonn_payments,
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

  defp answer(conn) do
    {:ok, raw, conn} = Plug.Conn.read_body(conn)
    body = Jason.decode!(raw, floats: :decimals)
    call = %{host: conn.host, path: conn.request_path, raw: raw, body: body}
    Agent.update(@name, &%{&1 | calls: [call | &1.calls]})

    case Agent.get(@name, & &1.fail) do
      nil ->
        route(conn, conn.request_path, body)

      status ->
        conn
        |> Plug.Conn.put_status(status)
        |> Req.Test.json(%{"Message" => "error", "Request" => body})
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

  defp route(conn, _path, _body),
    do: conn |> Plug.Conn.put_status(404) |> Req.Test.json(%{"Message" => "not found"})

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
