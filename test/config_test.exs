# an option overrides config, and no lib read bypasses the reader
defmodule PaymentProviders.ConfigTest do
  use ExUnit.Case, async: false

  import PaymentProviders.TestConfig, only: [with_config: 2]

  alias PaymentProviders.Provider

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
        "confirmation" => %{"confirmation_url" => "https://yookassa.test/pay/pay-1"}
      })
    end)

    with_config(:payment_providers,
      providers: ["yookassa"],
      yookassa_req_options: [plug: {Req.Test, __MODULE__}]
    )
  end

  test "the :providers option names the providers a checkout offers over config" do
    with_config(:payment_providers,
      providers: ["stripe"],
      yookassa: [shop_id: "shop-a", secret_key: "test_secret"]
    )

    assert Provider.offered("RUB") == []
    assert [provider] = Provider.offered("RUB", providers: ["yookassa"])
    assert {:ok, %{ref: "pay-1"}} = provider.start(@order, "https://shop.test/back", "k")
    assert_received {:auth, auth}
    assert auth == "Basic " <> Base.encode64("shop-a:test_secret")
  end

  test "every application env read in lib goes through PaymentProviders.Config" do
    assert bypasses() == []
  end

  defp bypasses do
    for path <- Path.wildcard(Path.join(@lib, "**/*.ex")),
        relative = Path.relative_to(path, @lib),
        relative != "payment_providers/config.ex",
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
