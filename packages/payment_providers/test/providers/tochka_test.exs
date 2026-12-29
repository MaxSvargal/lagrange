# Tochka Bank payment links in rubles, checked webhooks and refunds
defmodule PaymentProviders.Providers.TochkaTest do
  use ExUnit.Case, async: false

  import PaymentProviders.TestConfig, only: [with_config: 2]

  alias PaymentProviders.Providers.Tochka

  @order %{
    id: "order-5",
    attempt: 2,
    currency: "rub",
    total_cents: 123_450,
    email: "buyer@example.com",
    lines: [
      %{name: "Vase", unit_cents: 100_050, quantity: 1},
      %{name: "Cup", unit_cents: 11_700, quantity: 2}
    ]
  }

  setup do
    me = self()
    key = :public_key.generate_key({:rsa, 2048, 65_537})

    Req.Test.stub(__MODULE__, fn conn ->
      {:ok, raw, conn} = Plug.Conn.read_body(conn)
      body = if raw == "", do: nil, else: Jason.decode!(raw)
      [auth] = Plug.Conn.get_req_header(conn, "authorization")
      send(me, {:tochka, conn.method, conn.host, conn.request_path, body, auth})
      path = String.replace(conn.request_path, ~r{^/(uapi|sandbox/v2)/acquiring/v1\.0}, "")
      answer(conn, conn.method, path, body)
    end)

    with_config(:payment_providers,
      tochka_req_options: [plug: {Req.Test, __MODULE__}],
      tochka: [
        jwt: "live-jwt",
        customer_code: "300000092",
        merchant_id: "200000000001097",
        webhook_key: jwk(key)
      ]
    )

    %{key: key}
  end

  defp answer(conn, "POST", "/payments/op-1/refund", body) do
    Req.Test.json(conn, %{
      "Data" => %{
        "isRefund" => true,
        "operationId" => "op-1",
        "amount" => body["Data"]["amount"],
        "orderId" => 20
      }
    })
  end

  defp answer(conn, "GET", "/payments/op-1", _body) do
    refunds = Process.get(:refunds, [])

    Req.Test.json(conn, %{
      "Data" => %{
        "Operation" => [
          %{
            "operationId" => "op-1",
            "status" => Process.get(:status, "APPROVED"),
            "amount" => 1234.5,
            "paymentLinkId" => "order-5-2",
            "Order" => refunds
          }
        ]
      }
    })
  end

  defp answer(conn, "POST", "/payments" <> _create, body) do
    Req.Test.json(conn, %{
      "Data" => %{
        "status" => "CREATED",
        "amount" => body["Data"]["amount"],
        "operationId" => "op-1",
        "paymentLink" => "https://pay.example.test/order/?uuid=op-1"
      }
    })
  end

  @tag scenario: "billing/FR-1957/S1"
  test "billing/FR-1957/S1: the start sends rubles, the customer code, merchant and return URL" do
    assert {:ok, %{ref: "op-1", redirect: "https://pay.example.test/order/?uuid=op-1"}} =
             Tochka.start(@order, "https://shop.test/back", "order-order-5-2")

    assert_received {:tochka, "POST", _host, "/uapi/acquiring/v1.0/payments", body,
                     "Bearer live-jwt"}

    data = body["Data"]
    assert data["amount"] == 1234.5
    assert data["customerCode"] == "300000092"
    assert data["merchantId"] == "200000000001097"
    assert data["redirectUrl"] == "https://shop.test/back"
    assert data["paymentLinkId"] == "order-5-2"
    assert data["purpose"] == "Vase, Cup"
    refute Map.has_key?(data, "Items")
  end

  @tag scenario: "billing/FR-1957/S2"
  test "billing/FR-1957/S2: an approved payment reads in kopecks and names its order" do
    assert {:ok, %{status: :succeeded, amount: 123_450, currency: "RUB", order_id: "order-5"}} =
             Tochka.payment("op-1")

    Process.put(:status, "EXPIRED")
    assert {:ok, %{status: :canceled}} = Tochka.payment("op-1")
    Process.put(:status, "CREATED")
    assert {:ok, %{status: :pending}} = Tochka.payment("op-1")
  end

  @tag scenario: "billing/FR-1957/S3"
  test "billing/FR-1957/S3: an order in another currency is refused before any call" do
    assert {:error, {:currency, "USD"}} =
             Tochka.start(%{@order | currency: "usd"}, "https://shop.test/back", "k")

    refute_received {:tochka, _method, _host, _path, _body, _auth}
  end

  @tag scenario: "billing/FR-1957/S4"
  test "billing/FR-1957/S4: the sandbox token means test mode and the sandbox host" do
    assert Tochka.mode() == :live

    with_config(:payment_providers,
      tochka: [jwt: "sandbox.jwt.token", customer_code: "1234567ab"]
    )

    assert Tochka.mode() == :test
    assert Tochka.configured?()
    assert {:ok, _started} = Tochka.start(@order, "https://shop.test/back", "k")
    assert_received {:tochka, "POST", _host, "/sandbox/v2/acquiring/v1.0/payments", _body, _auth}

    with_config(:payment_providers, tochka: [jwt: "", customer_code: "1234567ab"])
    refute Tochka.configured?()
  end

  @tag scenario: "billing/FR-1958/S1"
  test "billing/FR-1958/S1: a signed payment webhook names its operation", %{key: key} do
    claims = %{
      "webhookType" => "acquiringInternetPayment",
      "operationId" => "op-1",
      "customerCode" => "300000092",
      "status" => "APPROVED"
    }

    assert {:ok, "op-1"} = Tochka.notification(sign(claims, key) <> "\n", [], nil)

    assert :ignore =
             Tochka.notification(sign(%{claims | "customerCode" => "999"}, key), [], nil)

    assert :ignore =
             Tochka.notification(sign(%{"webhookType" => "incomingPayment"}, key), [], nil)
  end

  @tag scenario: "billing/FR-1958/S2"
  test "billing/FR-1958/S2: a webhook signed by another key is unverified" do
    other = :public_key.generate_key({:rsa, 2048, 65_537})
    claims = %{"webhookType" => "acquiringInternetPayment", "operationId" => "op-1"}

    assert {:error, :unverified} = Tochka.notification(sign(claims, other), [], nil)
    assert {:error, :unverified} = Tochka.notification("not-a-jwt", [], nil)
  end

  @tag scenario: "billing/FR-1959/S1"
  test "billing/FR-1959/S1: a refund sends rubles and succeeds once Tochka lists it" do
    assert {:ok, "op-1/20"} = Tochka.refund("op-1", %{amount: 300, currency: "RUB"}, "r-1")

    assert_received {:tochka, "POST", _host, "/uapi/acquiring/v1.0/payments/op-1/refund",
                     %{"Data" => %{"amount" => 3.0}}, _auth}

    assert {:ok, :pending} = Tochka.refund_status("op-1/20")

    Process.put(:refunds, [%{"orderId" => "20", "type" => "refund", "amount" => 3.0}])
    assert {:ok, :succeeded} = Tochka.refund_status("op-1/20")
  end

  @tag scenario: "billing/FR-1960/S1"
  test "billing/FR-1960/S1: under a VAT type the start carries a receipt" do
    with_config(:payment_providers,
      tochka: [jwt: "live-jwt", customer_code: "300000092", vat_type: "vat22"]
    )

    assert Tochka.receipts?()
    assert {:ok, _started} = Tochka.start(@order, "https://shop.test/back", "k")

    assert_received {:tochka, "POST", _host, "/uapi/acquiring/v1.0/payments_with_receipt",
                     %{"Data" => data}, _auth}

    assert data["Client"] == %{"email" => "buyer@example.com"}

    assert [
             %{"name" => "Vase", "amount" => 1000.5, "quantity" => 1, "vatType" => "vat22"},
             %{"name" => "Cup", "amount" => 117.0, "quantity" => 2, "vatType" => "vat22"}
           ] = data["Items"]
  end

  defp jwk({:RSAPrivateKey, _version, n, e, _d, _p, _q, _dp, _dq, _qi, _other}) do
    %{
      "kty" => "RSA",
      "n" => Base.url_encode64(:binary.encode_unsigned(n), padding: false),
      "e" => Base.url_encode64(:binary.encode_unsigned(e), padding: false)
    }
  end

  defp sign(claims, key) do
    header = Base.url_encode64(Jason.encode!(%{"alg" => "RS256", "typ" => "JWT"}), padding: false)
    payload = Base.url_encode64(Jason.encode!(claims), padding: false)
    signature = :public_key.sign(header <> "." <> payload, :sha256, key)
    header <> "." <> payload <> "." <> Base.url_encode64(signature, padding: false)
  end
end
