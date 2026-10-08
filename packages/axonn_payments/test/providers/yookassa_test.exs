# guards: design/FR-335, YooKassa payments in exact rubles under one key
defmodule AxonnPayments.Providers.YooKassaTest do
  use ExUnit.Case, async: false

  alias AxonnPayments.Providers.YooKassa

  @order %{
    id: "order-5",
    attempt: 2,
    currency: "rub",
    total_cents: 1650,
    email: "buyer@example.com",
    lines: [
      %{name: "Vase", unit_cents: 1050, quantity: 1},
      %{name: "Cup", unit_cents: 300, quantity: 2}
    ]
  }

  setup do
    me = self()

    Req.Test.stub(__MODULE__, fn conn ->
      {:ok, raw, conn} = Plug.Conn.read_body(conn)
      body = if raw == "", do: nil, else: Jason.decode!(raw)
      [auth] = Plug.Conn.get_req_header(conn, "authorization")
      key = conn |> Plug.Conn.get_req_header("idempotence-key") |> List.first()
      send(me, {:yookassa, conn.method, conn.request_path, body, key, auth})
      answer(conn, conn.method, conn.request_path, body)
    end)

    Application.put_env(:axonn_payments, :yookassa_req_options, plug: {Req.Test, __MODULE__})
    Application.put_env(:axonn_payments, :yookassa, shop_id: 524_301, secret_key: "test_secret")

    on_exit(fn ->
      Application.delete_env(:axonn_payments, :yookassa_req_options)
      Application.delete_env(:axonn_payments, :yookassa)
      Application.delete_env(:axonn_payments, :yookassa_answer)
    end)

    :ok
  end

  defp answer(conn, "POST", "/v3/payments", body) do
    Req.Test.json(conn, %{
      "id" => "pay-1",
      "status" => "pending",
      "amount" => body["amount"],
      "confirmation" => %{
        "type" => "redirect",
        "confirmation_url" => "https://yoomoney.ru/pay/pay-1"
      }
    })
  end

  defp answer(conn, "GET", "/v3/payments/pay-1", _body) do
    Req.Test.json(
      conn,
      Application.get_env(:axonn_payments, :yookassa_answer, %{
        "id" => "pay-1",
        "status" => "succeeded",
        "amount" => %{"value" => "16.50", "currency" => "RUB"},
        "metadata" => %{"order_id" => "order-5"}
      })
    )
  end

  defp answer(conn, "POST", "/v3/refunds", body) do
    Req.Test.json(conn, %{"id" => "refund-1", "status" => "succeeded", "amount" => body["amount"]})
  end

  defp answer(conn, "GET", "/v3/refunds/refund-1", _body),
    do: Req.Test.json(conn, %{"id" => "refund-1", "status" => "pending"})

  defp answer(conn, _method, _path, _body),
    do: conn |> Plug.Conn.put_status(404) |> Req.Test.json(%{"code" => "not_found"})

  test "a start sends the total in rubles with the key and returns the confirmation page" do
    assert YooKassa.start(@order, "https://shop.test/back", "order-order-5-2") ==
             {:ok, %{ref: "pay-1", redirect: "https://yoomoney.ru/pay/pay-1"}}

    assert_received {:yookassa, "POST", "/v3/payments", body, "order-order-5-2", auth}
    assert auth == "Basic " <> Base.encode64("524301:test_secret")
    assert body["amount"] == %{"value" => "16.50", "currency" => "RUB"}
    assert body["capture"] == true

    assert body["confirmation"] == %{
             "type" => "redirect",
             "return_url" => "https://shop.test/back"
           }

    assert body["metadata"] == %{"order_id" => "order-5", "attempt" => 2}
  end

  test "a fetched payment gives its status and exact amount in kopecks" do
    assert YooKassa.payment("pay-1") ==
             {:ok, %{status: :succeeded, amount: 1650, currency: "RUB", order_id: "order-5"}}
  end

  test "an amount that is not whole kopecks is no amount, so it never matches" do
    Application.put_env(:axonn_payments, :yookassa_answer, %{
      "status" => "succeeded",
      "amount" => %{"value" => "16.505", "currency" => "RUB"}
    })

    assert {:ok, %{amount: nil}} = YooKassa.payment("pay-1")
  end

  test "a payment that cannot be fetched is an error" do
    assert {:error, {:yookassa, 404, _body}} = YooKassa.payment("missing")
  end

  test "a notification names the payment of a payment event and ignores the rest" do
    body = fn event -> Jason.encode!(%{"event" => event, "object" => %{"id" => "pay-1"}}) end

    assert YooKassa.notification(body.("payment.succeeded"), [], {185, 71, 76, 10}) ==
             {:ok, "pay-1"}

    assert YooKassa.notification(body.("refund.succeeded"), [], {185, 71, 76, 10}) == :ignore
    assert YooKassa.notification("not json", [], {185, 71, 76, 10}) == :ignore
  end

  test "a notification from outside YooKassa's addresses is unverified" do
    body = Jason.encode!(%{"event" => "payment.succeeded", "object" => %{"id" => "pay-1"}})

    for ip <- [{77, 75, 156, 11}, {77, 75, 154, 200}, {0x2A02, 0x5180, 0, 0, 0, 0, 0, 1}] do
      assert YooKassa.notification(body, [], ip) == {:ok, "pay-1"}
    end

    for ip <- [
          {8, 8, 8, 8},
          {185, 71, 76, 32},
          {77, 75, 156, 12},
          {127, 0, 0, 1},
          {0x2A02, 0x5181, 0, 0, 0, 0, 0, 1}
        ] do
      assert YooKassa.notification(body, [], ip) == {:error, :unverified}
    end

    assert YooKassa.refused_status() == 200
  end

  test "a refund posts the amount with its key and its status is read back" do
    assert YooKassa.refund("pay-1", %{amount: 500, currency: "RUB"}, "refund-order-5-0") ==
             {:ok, "refund-1"}

    assert_received {:yookassa, "POST", "/v3/refunds", body, "refund-order-5-0", _auth}

    assert body == %{
             "payment_id" => "pay-1",
             "amount" => %{"value" => "5.00", "currency" => "RUB"}
           }

    assert YooKassa.refund_status("refund-1") == {:ok, :pending}
  end

  test "it is configured with both keys, in test mode on a test_ key" do
    assert YooKassa.configured?()
    assert YooKassa.mode() == :test
    assert YooKassa.currencies() == ["RUB"]

    Application.put_env(:axonn_payments, :yookassa, shop_id: "1", secret_key: "live_x")
    assert YooKassa.mode() == :live

    Application.put_env(:axonn_payments, :yookassa, shop_id: "", secret_key: "live_x")
    refute YooKassa.configured?()
    assert YooKassa.start(@order, "https://shop.test/back", "k") == {:error, :not_set_up}
  end
end
