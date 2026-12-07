# an account's options carry its own credentials, never the application's, and hand each exchange back
defmodule PaymentProviders.CredentialsTest do
  use ExUnit.Case, async: false

  @moduletag :capture_log

  import PaymentProviders.TestConfig

  alias PaymentProviders.{Provider, Providers}

  @real [Providers.Stripe, Providers.YooKassa, Providers.AmeriaBank, Providers.Tochka]

  @order %{
    id: "order-9",
    currency: "RUB",
    total_cents: 1000,
    lines: [%{name: "Cup", unit_cents: 1000, quantity: 1}]
  }

  setup do
    me = self()

    Req.Test.stub(__MODULE__, fn conn ->
      [auth] = Plug.Conn.get_req_header(conn, "authorization")
      send(me, {:auth, auth})

      Req.Test.json(conn, %{
        "id" => "pay-1",
        "confirmation" => %{"confirmation_url" => "https://yookassa.test/pay/pay-1"}
      })
    end)

    with_config(:payment_providers,
      secret_key: "sk_live_release",
      webhook_secret: "whsec_release",
      yookassa: [shop_id: "shop-release", secret_key: "secret-release", vat_code: 1],
      ameriabank: [client_id: "c", username: "u", password: "p", bindings: "true"],
      tochka: [jwt: "jwt-release", customer_code: "code-release", vat_type: "vat22"],
      yookassa_req_options: [plug: {Req.Test, __MODULE__}],
      order_numbers: PaymentProviders.OrderNumbers
    )

    :ok
  end

  test "a call with an account's options sends its credentials and hands each exchange over" do
    me = self()

    opts =
      Providers.YooKassa.config(%{shop_id: "shop-o", secret_key: "secret-o"}) ++
        [on_exchange: &send(me, {:exchange, &1})]

    assert {:ok, %{ref: "pay-1"}} =
             Provider.apply_with(
               Providers.YooKassa,
               :start,
               [@order, "https://x/back", "k"],
               opts
             )

    assert_received {:auth, auth}
    assert auth == "Basic " <> Base.encode64("shop-o:secret-o")
    assert_received {:exchange, %{request: %Req.Request{}, outcome: :ok, duration_ms: ms}}
    assert is_integer(ms)
  end

  test "an account missing a credential reads none of the application's" do
    for provider <- @real do
      opts = provider.config(%{})

      refute provider.configured?(opts), "#{inspect(provider)} took the release's credentials"
      assert provider.configured?([])
    end

    refute Providers.YooKassa.receipts?(Providers.YooKassa.config(%{}))
    refute Providers.AmeriaBank.recurring?(Providers.AmeriaBank.config(%{}))

    assert {:error, :not_set_up} =
             Provider.apply_with(
               Providers.YooKassa,
               :payment,
               ["pay-1"],
               Providers.YooKassa.config(%{})
             )

    refute_received {:auth, _auth}
  end

  test "an account's settings reach the call" do
    opts = Providers.YooKassa.config(%{shop_id: "s", secret_key: "k", vat_code: 4})

    assert Providers.YooKassa.receipt(Map.put(@order, :email, "a@b.c"), opts).items
           |> hd()
           |> Map.get(:vat_code) == 4

    for provider <- [Providers.YooKassa, Providers.AmeriaBank, Providers.Tochka],
        field <- Keyword.keys(provider.settings_schema()) do
      [{_key, entries}] = provider.config(%{})

      assert Keyword.has_key?(entries, field),
             "#{inspect(provider)} drops its setting #{field}"
    end
  end

  test "an exchange that failed names the failure's kind" do
    Req.Test.stub(__MODULE__, fn conn ->
      conn |> Plug.Conn.put_status(401) |> Req.Test.json(%{"error" => "no"})
    end)

    me = self()

    PaymentProviders.Http.request(:stripe, [plug: {Req.Test, __MODULE__}], [url: "http://x/y"],
      on_exchange: &send(me, {:exchange, &1})
    )

    assert_received {:exchange, %{outcome: :unauthorized}}
  end

  test "features/1 names what a provider can do" do
    assert Provider.features(Providers.Stripe) == [:one_time, :recurring, :refund]
    assert :receipt in Provider.features(Providers.YooKassa)
  end
end
