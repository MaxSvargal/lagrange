# each test reads its own payments config, and no lib read bypasses the reader
defmodule LagrangePayments.ConfigTest do
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias LagrangePayments.Provider

  @order %{
    id: "order-7",
    currency: "rub",
    total_cents: 1000,
    lines: [%{name: "Cup", unit_cents: 1000, quantity: 1}]
  }
  @lib Path.expand("../lib", __DIR__)
  @reads [:get_env, :fetch_env, :fetch_env!, :get_all_env]

  setup do
    me = self()

    Req.Test.stub(__MODULE__, fn conn ->
      [auth] = Plug.Conn.get_req_header(conn, "authorization")
      send(me, {:auth, auth})

      Req.Test.json(conn, %{
        "id" => "pay-1",
        "confirmation" => %{"confirmation_url" => "https://yoomoney.ru/pay/pay-1"}
      })
    end)

    with_config(:lagrange_payments,
      providers: ["yookassa"],
      yookassa_req_options: [plug: {Req.Test, __MODULE__}]
    )
  end

  defp started_with(shop_id) do
    with_config(:lagrange_payments, yookassa: [shop_id: shop_id, secret_key: "test_secret"])

    assert [provider] = Provider.offered("RUB")
    assert {:ok, %{ref: "pay-1"}} = provider.start(@order, "https://shop.test/back", "k")
    assert_received {:auth, auth}
    refute Application.get_env(:lagrange_payments, :yookassa, [])[:shop_id] == shop_id
    auth
  end

  @tag subject: "testing/FR-1464/S1/two-async-tests-each-read-their-own-provider-settings"
  test "one test's YooKassa request carries its own shop id" do
    assert started_with("shop-a") == "Basic " <> Base.encode64("shop-a:test_secret")
  end

  @tag subject: "testing/FR-1464/S1/two-async-tests-each-read-their-own-provider-settings"
  test "another test's YooKassa request carries its own shop id" do
    assert started_with("shop-b") == "Basic " <> Base.encode64("shop-b:test_secret")
  end

  @tag subject: "testing/FR-1464/S2/no-payments-read-bypasses-the-reader"
  test "every application env read in lib goes through LagrangePayments.Config" do
    assert bypasses() == []
  end

  defp bypasses do
    for path <- Path.wildcard(Path.join(@lib, "**/*.ex")),
        relative = Path.relative_to(path, @lib),
        relative != "lagrange_payments/config.ex",
        not String.starts_with?(relative, "mix/"),
        line <- reads(path),
        do: "lib/#{relative}:#{line}"
  end

  defp reads(path) do
    {_ast, lines} =
      path
      |> File.read!()
      |> Code.string_to_quoted!(file: path)
      |> Macro.prewalk([], fn
        {{:., meta, [{:__aliases__, _, [:Application]}, fun]}, _, _args} = node, acc
        when fun in @reads ->
          {node, [meta[:line] | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(lines)
  end
end
