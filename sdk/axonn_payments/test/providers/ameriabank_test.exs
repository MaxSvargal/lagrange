# guards: design/FR-433, AmeriaBank payments in exact dram under one order number
defmodule AxonnPayments.Providers.AmeriaBankTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import AxonnTestKit.Config, only: [with_config: 2, without_config: 2]

  alias AxonnPayments.Notification
  alias AxonnPayments.Providers.AmeriaBank
  alias AxonnPayments.Test.{AmeriaBankStub, MemoryOrderNumbers}

  @password "s3cr3t-merchant-pass"
  @order %{
    id: "7d1e5c2a-9b4f-4e1a-8c3d-2f6b0a9e4d71",
    attempt: 1,
    currency: "AMD",
    total_cents: 105_000,
    email: "buyer@example.com",
    lines: [%{name: "Ani Petrosyan's vase", unit_cents: 105_000, quantity: 1}]
  }

  defmodule Overflowing do
    @moduledoc false
    def number(_key),
      do: {:ok, AxonnTestKit.Config.get_env(:axonn_payments, :overflowing_number), :new}

    def renumber(_key), do: {:error, :unused}
  end

  setup do
    AmeriaBankStub.start()
    start_supervised!(MemoryOrderNumbers)

    with_config(:axonn_payments,
      ameriabank: [
        client_id: "5a44237f-0000-4000-8000-000000000001",
        username: "merchant",
        password: @password,
        mode: "live"
      ],
      order_numbers: MemoryOrderNumbers
    )
  end

  describe "design/FR-433/S1" do
    test "one payment of the exact dram amount under an integer number, naming the order" do
      assert {:ok, %{ref: ref, redirect: redirect}} =
               AmeriaBank.start(
                 @order,
                 "https://shop.example/checkout/return?order=1",
                 "order-k-1"
               )

      assert [%{host: "services.ameriabank.am", raw: raw, body: body}] =
               AmeriaBankStub.calls("InitPayment")

      assert raw =~ ~s("Amount":1050.00)
      assert body["Currency"] == "051"
      assert is_integer(body["OrderID"]) and body["OrderID"] in 1..2_147_483_647
      assert Jason.decode!(body["Opaque"])["o"] == @order.id
      assert body["BackURL"] == "https://shop.example/checkout/return?order=1&"
      refute body["Description"] =~ "buyer@example.com"
      refute body["Description"] =~ "Petrosyan"

      [_m, id, _expires] = String.split(ref, ".")
      assert String.starts_with?(ref, "l.")

      assert %URI{host: "services.ameriabank.am", path: "/VPOS/Payments/Pay", query: query} =
               URI.parse(redirect)

      assert URI.decode_query(query) == %{"id" => id, "lang" => "am"}
    end

    test "a failing request logs and returns nothing with the password" do
      AmeriaBankStub.fail(500)

      log =
        capture_log([level: :debug], fn ->
          assert {:error, error} = AmeriaBank.start(@order, "https://shop.example/r", "order-k-2")
          refute inspect(error) =~ @password
        end)

      refute log =~ @password
    end

    test "a paid payment in 051 of 1050.00 pays the order of 105000 luma" do
      {:ok, %{ref: ref}} = AmeriaBank.start(@order, "https://shop.example/r", "order-k-3")
      [_m, id, _expires] = String.split(ref, ".")

      AmeriaBankStub.settle(id, %{
        "OrderStatus" => "2",
        "Amount" => Decimal.new("1050.00"),
        "Currency" => "051"
      })

      assert {:ok, %{status: :succeeded, amount: 105_000, currency: "AMD", order_id: order_id}} =
               AmeriaBank.payment(ref)

      assert order_id == @order.id

      order = %{id: @order.id, state: :pending, total_cents: 105_000, currency: "AMD"}
      me = self()

      orders = %{
        find: fn "ameriabank", ^ref -> {:ok, order} end,
        get: fn _id -> {:ok, order} end,
        mark_paid: fn order, payment ->
          send(me, {:paid, order.id, payment})
          {:ok, order}
        end
      }

      assert {:ok, :paid} = Notification.confirm(AmeriaBank, ref, orders)
      assert_received {:paid, _id, %{provider: "ameriabank", ref: ^ref}}
    end
  end

  describe "design/FR-433/S2" do
    test "a number outside 1..2147483647 starts nothing and sends nothing" do
      with_config(:axonn_payments, order_numbers: Overflowing)

      for n <- [2_147_483_648, 0] do
        with_config(:axonn_payments, overflowing_number: n)

        assert AmeriaBank.start(@order, "https://shop.example/r", "order-k-4") ==
                 {:error, {:order_number_out_of_range, n}}
      end

      assert AmeriaBankStub.calls() == []
    end
  end

  test "it is offered only with all three credentials and an order-number source" do
    assert AmeriaBank.configured?()

    without_config(:axonn_payments, [:order_numbers])
    refute AmeriaBank.configured?()

    with_config(:axonn_payments,
      order_numbers: MemoryOrderNumbers,
      ameriabank: [client_id: "c", username: "u", password: ""]
    )

    refute AmeriaBank.configured?()
  end

  test "a payment is read on the host of the mode it was started in" do
    {:ok, %{ref: ref}} = AmeriaBank.start(@order, "https://shop.example/r", "order-k-5")
    with_config(:axonn_payments, ameriabank: Keyword.put(config(), :mode, "test"))

    assert {:ok, %{status: :pending}} = AmeriaBank.payment(ref)
    assert [%{host: "services.ameriabank.am"}] = AmeriaBankStub.calls("GetPaymentDetails")
  end

  test "a payment whose Opaque names nothing of ours names a foreign order, never none" do
    {:ok, %{ref: ref}} = AmeriaBank.start(@order, "https://shop.example/r", "order-k-6")
    [_m, id, _expires] = String.split(ref, ".")
    AmeriaBankStub.settle(id, %{"Opaque" => "Test"})

    assert {:ok, %{order_id: "foreign"}} = AmeriaBank.payment(ref)
  end

  defp config, do: AxonnTestKit.Config.get_env(:axonn_payments, :ameriabank)
end
