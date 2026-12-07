# AmeriaBank payments in exact dram under one order number
defmodule PaymentProviders.Providers.AmeriaBankTest do
  # Sync: node_global -- MemoryOrderNumbers and the AmeriaBank stub are named processes shared by the whole run.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import PaymentProviders.TestConfig, only: [with_config: 2, without_config: 2]

  alias PaymentProviders.Notification
  alias PaymentProviders.Providers.AmeriaBank
  alias PaymentProviders.Test.{AmeriaBankStub, MemoryOrderNumbers}

  @password "s3cr3t-merchant-pass"
  @order %{
    id: "7d1e5c2a-9b4f-4e1a-8c3d-2f6b0a9e4d71",
    attempt: 1,
    currency: "AMD",
    total_cents: 105_000,
    email: "buyer@example.com",
    lines: [%{name: "Ani Petrosyan's vase", unit_cents: 105_000, quantity: 1}]
  }

  defmodule Counting do
    @moduledoc false
    def number(key) do
      send(self(), {:number, key})
      PaymentProviders.TestConfig.get_env(:payment_providers, :counting_answer).(key)
    end

    def renumber(key) do
      send(self(), {:renumber, key})
      {:ok, :rand.uniform(1_000_000)}
    end
  end

  defmodule Overflowing do
    @moduledoc false
    def number(_key),
      do:
        {:ok, PaymentProviders.TestConfig.get_env(:payment_providers, :overflowing_number), :new}

    def renumber(_key), do: {:error, :unused}
  end

  setup do
    AmeriaBankStub.start()
    start_supervised!(MemoryOrderNumbers)

    with_config(:payment_providers,
      ameriabank: [
        client_id: "5a44237f-0000-4000-8000-000000000001",
        username: "merchant",
        password: @password,
        mode: "live"
      ],
      order_numbers: MemoryOrderNumbers
    )
  end

  describe "starting a payment" do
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

  describe "the order number's range" do
    test "a number outside 1..2147483647 starts nothing and sends nothing" do
      with_config(:payment_providers, order_numbers: Overflowing)

      for n <- [2_147_483_648, 0] do
        with_config(:payment_providers, overflowing_number: n)

        assert AmeriaBank.start(@order, "https://shop.example/r", "order-k-4") ==
                 {:error, {:order_number_out_of_range, n}}
      end

      assert AmeriaBankStub.calls() == []
    end
  end

  test "it is offered only with all three credentials and an order-number source" do
    assert AmeriaBank.configured?()

    without_config(:payment_providers, [:order_numbers])
    refute AmeriaBank.configured?()

    with_config(:payment_providers,
      order_numbers: MemoryOrderNumbers,
      ameriabank: [client_id: "c", username: "u", password: ""]
    )

    refute AmeriaBank.configured?()
  end

  describe "a payment started in test" do
    test "a payment started in test stays on the test host and its amount rule after a switch to live" do
      with_config(:payment_providers, ameriabank: Keyword.put(config(), :mode, "test"))
      {:ok, %{ref: ref}} = AmeriaBank.start(@order, "https://shop.example/r", "order-k-5")
      [_m, id, _expires] = String.split(ref, ".")

      AmeriaBankStub.settle(id, %{
        "OrderStatus" => "2",
        "Amount" => Decimal.new("10.00"),
        "Currency" => "051"
      })

      with_config(:payment_providers, ameriabank: Keyword.put(config(), :mode, "live"))

      assert {:ok, %{status: :succeeded, amount: 105_000, currency: "AMD"}} =
               AmeriaBank.payment(ref)

      assert %{host: "servicestest.ameriabank.am"} =
               List.last(AmeriaBankStub.calls("GetPaymentDetails"))

      {:ok, _started} = AmeriaBank.start(@order, "https://shop.example/r", "order-k-5b")
      assert %{host: "services.ameriabank.am"} = List.last(AmeriaBankStub.calls("InitPayment"))
    end
  end

  describe "the mode's host and amount" do
    setup do
      with_config(:payment_providers, ameriabank: Keyword.put(config(), :mode, "test"))
      :ok
    end

    test "test mode sends 10 AMD and reports the order's amount once the bank took exactly that" do
      order = %{@order | total_cents: 250_000}
      {:ok, %{ref: ref}} = AmeriaBank.start(order, "https://shop.example/r", "order-t-1")

      assert [%{raw: raw}] = AmeriaBankStub.calls("InitPayment")
      assert raw =~ ~s("Amount":10.00)

      [_m, id, _expires] = String.split(ref, ".")

      AmeriaBankStub.settle(id, %{
        "OrderStatus" => "2",
        "Amount" => Decimal.new("10.00"),
        "Currency" => "AMD"
      })

      assert {:ok, %{status: :succeeded, amount: 250_000, currency: "AMD"}} =
               AmeriaBank.payment(ref)

      assert {:ok, :paid} = Notification.confirm(AmeriaBank, ref, orders(ref, 250_000))
    end

    test "live mode reads the bank's 10 AMD and leaves the order unpaid" do
      with_config(:payment_providers, ameriabank: Keyword.put(config(), :mode, "live"))
      order = %{@order | total_cents: 250_000}
      {:ok, %{ref: ref}} = AmeriaBank.start(order, "https://shop.example/r", "order-t-2")
      [_m, id, _expires] = String.split(ref, ".")

      AmeriaBankStub.settle(id, %{
        "OrderStatus" => "2",
        "Amount" => Decimal.new("10.00"),
        "Currency" => "051"
      })

      capture_log(fn ->
        assert {:ok, :mismatch} = Notification.confirm(AmeriaBank, ref, orders(ref, 250_000))
      end)
    end

    test "an Opaque that does not parse leaves the order unpaid in both modes" do
      for mode <- ["test", "live"] do
        with_config(:payment_providers, ameriabank: Keyword.put(config(), :mode, mode))

        {:ok, %{ref: ref}} =
          AmeriaBank.start(@order, "https://shop.example/r", "order-t-3-" <> mode)

        [_m, id, _expires] = String.split(ref, ".")

        AmeriaBankStub.settle(id, %{
          "OrderStatus" => "2",
          "Amount" => Decimal.new(if mode == "test", do: "10.00", else: "1050.00"),
          "Currency" => "051",
          "Opaque" => "{not json"
        })

        capture_log(fn ->
          assert {:ok, :mismatch} = Notification.confirm(AmeriaBank, ref, orders(ref, 105_000))
        end)
      end
    end
  end

  describe "the status mapping (D1)" do
    test "every OrderStatus maps to D1's column, an empty one canceled once the page expired" do
      {:ok, %{ref: ref}} = AmeriaBank.start(@order, "https://shop.example/r", "order-s-1")
      ["l", id, _expires] = String.split(ref, ".")
      expired = "l.#{id}.#{System.os_time(:second) - 1}"

      for {status, live, dead} <- [
            {"", :pending, :canceled},
            {"0", :pending, :canceled},
            {"1", :waiting_for_capture, :waiting_for_capture},
            {"2", :succeeded, :succeeded},
            {"3", :canceled, :canceled},
            {"4", :canceled, :canceled},
            {"5", :pending, :pending},
            {"6", :canceled, :canceled}
          ] do
        AmeriaBankStub.settle(id, %{"OrderStatus" => status})

        capture_log(fn ->
          assert {:ok, %{status: ^live}} = AmeriaBank.payment(ref), "#{inspect(status)} live"

          assert {:ok, %{status: ^dead}} = AmeriaBank.payment(expired),
                 "#{inspect(status)} expired"
        end)
      end
    end
  end

  test "a declined payment carries the bank's reason; another closed one carries none" do
    {:ok, %{ref: ref}} = AmeriaBank.start(@order, "https://shop.example/r", "order-d-1")
    ["l", id, _expires] = String.split(ref, ".")

    AmeriaBankStub.settle(id, %{"OrderStatus" => "6", "Description" => "Card declined"})
    assert {:ok, %{status: :canceled, reason: "Card declined"}} = AmeriaBank.payment(ref)

    AmeriaBankStub.settle(id, %{"OrderStatus" => "3"})
    assert {:ok, %{status: :canceled, reason: nil}} = AmeriaBank.payment(ref)
  end

  describe "a started payment naming another order" do
    test "a started payment that names another order, or none, is renumbered once and never sent to" do
      with_config(:payment_providers,
        order_numbers: Counting,
        counting_answer: fn _key -> {:ok, 4242, :new} end
      )

      for opaque <- [Jason.encode!(%{v: 1, o: "another-order", a: 105_000, c: "AMD"}), "Test"] do
        AmeriaBankStub.preset(%{
          "OrderStatus" => "2",
          "Opaque" => opaque,
          "Amount" => Decimal.new("1050.00")
        })

        capture_log(fn ->
          assert {:ok, %{ref: ref, redirect: redirect}} =
                   AmeriaBank.start(@order, "https://shop.example/r", "order-c-1")

          [_m, id, _expires] = String.split(ref, ".")
          assert %{"id" => ^id} = URI.decode_query(URI.parse(redirect).query)

          assert [%{body: %{"PaymentID" => foreign}}, %{body: %{"PaymentID" => ^id}}] =
                   Enum.take(AmeriaBankStub.calls("GetPaymentDetails"), -2)

          assert {:ok, %{order_id: order_id}} = AmeriaBank.payment(ref)
          assert order_id == @order.id

          foreign_ref = "l.#{foreign}.#{System.os_time(:second) + 600}"

          assert {:ok, :mismatch} =
                   Notification.confirm(AmeriaBank, foreign_ref, orders(foreign_ref, 105_000))
        end)

        assert_received {:renumber, "order-c-1"}
        refute_received {:renumber, _key}
      end
    end
  end

  describe "a key numbered too long ago" do
    test "a key numbered longer ago than the page lives is renumbered before its one InitPayment" do
      for {minutes, renumbered?} <- [{21, true}, {5, false}] do
        taken_at = DateTime.add(DateTime.utc_now(), -minutes * 60, :second)

        with_config(:payment_providers,
          order_numbers: Counting,
          counting_answer: fn _key -> {:ok, 99, {:existing, taken_at}} end
        )

        before = length(AmeriaBankStub.calls("InitPayment"))

        assert {:ok, _started} =
                 AmeriaBank.start(@order, "https://shop.example/r", "order-a-#{minutes}")

        assert length(AmeriaBankStub.calls("InitPayment")) == before + 1

        if renumbered?,
          do: assert_received({:renumber, _key}),
          else: refute_received({:renumber, _key})
      end
    end
  end

  describe "a price in fractions of a dram" do
    test "a price in fractions of a dram is refused with nothing sent, and the log names whole dram" do
      order = %{
        @order
        | total_cents: 105_050,
          lines: [%{name: "Vase", unit_cents: 105_050, quantity: 1}]
      }

      log =
        capture_log(fn ->
          assert {:error, :amount_not_accepted} =
                   AmeriaBank.start(order, "https://shop.example/r", "order-f-1")
        end)

      assert log =~ "whole dram"
      assert log =~ "Vase"
      assert AmeriaBankStub.calls() == []
    end

    @tag scenario: "billing/FR-1954/S1"
    test "a price in fractions of a dram with its currency in lower case is refused too" do
      order = %{
        @order
        | currency: "amd",
          total_cents: 105_050,
          lines: [%{name: "Vase", unit_cents: 105_050, quantity: 1}]
      }

      capture_log(fn ->
        assert {:error, :amount_not_accepted} =
                 AmeriaBank.start(order, "https://shop.example/r", "order-f-2")
      end)

      assert AmeriaBankStub.calls() == []
    end

    test "a dollar price in cents is sent to the bank as it is" do
      with_config(:payment_providers, ameriabank: Keyword.put(config(), :currencies, "AMD,USD"))
      order = %{@order | currency: "USD", total_cents: 1234}

      assert {:ok, _started} = AmeriaBank.start(order, "https://shop.example/r", "order-u-1")
      assert [%{raw: raw, body: %{"Currency" => "840"}}] = AmeriaBankStub.calls("InitPayment")
      assert raw =~ ~s("Amount":12.34)
    end

    test "an order with nothing to pay is never sent" do
      assert {:error, :nothing_to_pay} =
               AmeriaBank.start(%{@order | total_cents: 0}, "https://shop.example/r", "order-z-1")

      assert AmeriaBankStub.calls() == []
    end
  end

  describe "the description (D1)" do
    use ExUnitProperties

    property "is valid UTF-8, at most 125 graphemes, and holds no buyer email" do
      check all(
              name <-
                one_of([
                  string(:printable),
                  string([?Ա..?ֆ, ?\s], min_length: 1, max_length: 300)
                ]),
              local <- string(:alphanumeric, min_length: 1, max_length: 20),
              max_runs: 50
            ) do
        with_config(:payment_providers, app_name: name)
        email = local <> "@buyer.example"
        key = "order-d-" <> Integer.to_string(System.unique_integer([:positive]))

        {:ok, _started} =
          AmeriaBank.start(%{@order | email: email}, "https://shop.example/r", key)

        description = List.last(AmeriaBankStub.calls("InitPayment")).body["Description"]
        assert String.valid?(description)
        assert String.length(description) <= 125
        refute description =~ "@buyer.example"
      end
    end

    test "a name the bank cannot show falls back to the order number" do
      id = String.slice(@order.id, 0, 8)

      for {name, key, shown} <- [
            {"Tasks", "order-d-latin", "Tasks order " <> id},
            {"Բարև խանութ", "order-d-armenian", "Order " <> id}
          ] do
        with_config(:payment_providers, app_name: name)
        {:ok, _started} = AmeriaBank.start(@order, "https://shop.example/r", key)
        assert List.last(AmeriaBankStub.calls("InitPayment")).body["Description"] == shown
      end
    end
  end

  test "a payment whose Opaque names nothing of ours names a foreign order, never none" do
    {:ok, %{ref: ref}} = AmeriaBank.start(@order, "https://shop.example/r", "order-k-6")
    [_m, id, _expires] = String.split(ref, ".")
    AmeriaBankStub.settle(id, %{"Opaque" => "Test"})

    assert {:ok, %{order_id: "foreign"}} = AmeriaBank.payment(ref)
  end

  describe "refunds (D6)" do
    use ExUnitProperties

    test "a refund whose answer was lost is sent once and answers the same ref" do
      ref = paid(105_000, "live")
      AmeriaBankStub.drop_after("RefundPayment")
      money = %{amount: 50_000, currency: "AMD", refunded: 0}

      assert {:error, _lost} = AmeriaBank.refund(ref, money, "refund-1")
      assert {:ok, refund_ref} = AmeriaBank.refund(ref, money, "refund-1")
      assert [_one] = AmeriaBankStub.calls("RefundPayment")
      assert refund_ref =~ ~r{^l\.[^/]+/50000$}
      assert {:ok, :succeeded} = AmeriaBank.refund_status(refund_ref)
    end

    test "a refunded total that matches neither sends nothing and is logged" do
      ref = paid(105_000, "live")
      [_m, id, _expires] = String.split(ref, ".")
      AmeriaBankStub.settle(id, %{"RefundedAmount" => Decimal.new("120.00")})

      log =
        capture_log(fn ->
          assert {:error, {:refunded_elsewhere, 12_000}} =
                   AmeriaBank.refund(
                     ref,
                     %{amount: 50_000, currency: "AMD", refunded: 0},
                     "refund-2"
                   )
        end)

      assert log =~ "elsewhere"
      assert AmeriaBankStub.calls("RefundPayment") == []
    end

    test "refund_status is pending until the bank's refunded total reaches the target" do
      ref = paid(105_000, "live")
      [_m, id, _expires] = String.split(ref, ".")
      assert {:ok, :pending} = AmeriaBank.refund_status("l.#{id}/50000")
      AmeriaBankStub.settle(id, %{"RefundedAmount" => Decimal.new("500.00")})
      assert {:ok, :succeeded} = AmeriaBank.refund_status("l.#{id}/50000")
    end

    test "test-mode refunds are scaled cumulatively to the 10 AMD taken" do
      ref = paid(250_000, "test")

      assert {:ok, _ref} =
               AmeriaBank.refund(ref, %{amount: 50_000, currency: "AMD", refunded: 0}, "r-0")

      assert {:ok, _ref} =
               AmeriaBank.refund(
                 ref,
                 %{amount: 200_000, currency: "AMD", refunded: 50_000},
                 "r-1"
               )

      assert [~s("Amount":2.00), ~s("Amount":8.00)] =
               for(
                 %{raw: raw} <- AmeriaBankStub.calls("RefundPayment"),
                 do: Regex.run(~r/"Amount":[\d.]+/, raw) |> hd()
               )
    end

    property "test-mode refunds of any split of any total sum to exactly 10 AMD, none negative" do
      check all(
              total <- map(integer(1..100_000), &(&1 * 100)),
              cuts <- list_of(integer(1..10_000_000), max_length: 6),
              max_runs: 40
            ) do
        AmeriaBankStub.reset()
        ref = paid(total, "test")
        splits = split(total, cuts)

        Enum.reduce(splits, 0, fn amount, refunded ->
          assert {:ok, refund_ref} =
                   AmeriaBank.refund(
                     ref,
                     %{amount: amount, currency: "AMD", refunded: refunded},
                     "r"
                   )

          assert {:ok, :succeeded} = AmeriaBank.refund_status(refund_ref)
          refunded + amount
        end)

        sent =
          for %{body: %{"Amount" => amount}} <- AmeriaBankStub.calls("RefundPayment"), do: amount

        assert Enum.all?(sent, &(not Decimal.negative?(&1)))

        assert Decimal.eq?(
                 Enum.reduce(sent, Decimal.new(0), &Decimal.add/2),
                 Decimal.new("10.00")
               )
      end
    end

    test "a test payment is refunded on the test host after a switch to live" do
      ref = paid(250_000, "test")
      with_config(:payment_providers, ameriabank: Keyword.put(config(), :mode, "live"))

      assert {:ok, _ref} =
               AmeriaBank.refund(ref, %{amount: 250_000, currency: "AMD", refunded: 0}, "r")

      assert [%{host: "servicestest.ameriabank.am", raw: raw}] =
               AmeriaBankStub.calls("RefundPayment")

      assert raw =~ ~s("Amount":10.00)
    end

    test "an unsettled whole refund within 72 hours is a void, a partial one waits" do
      with_config(:payment_providers,
        ameriabank: Keyword.put(config(), :unsettled_codes, ["UNSETTLED"])
      )

      ref = paid(105_000, "live")
      [_m, id, expires] = String.split(ref, ".")
      an_hour_ago = "l.#{id}.#{String.to_integer(expires) - 3600}"
      AmeriaBankStub.refund_code("UNSETTLED")

      assert {:error, :awaiting_settlement} =
               AmeriaBank.refund(
                 an_hour_ago,
                 %{amount: 50_000, currency: "AMD", refunded: 0},
                 "r-p"
               )

      assert AmeriaBankStub.calls("CancelPayment") == []

      assert {:ok, void} =
               AmeriaBank.refund(
                 an_hour_ago,
                 %{amount: 105_000, currency: "AMD", refunded: 0},
                 "r-w"
               )

      assert void == "l.#{id}/void"
      assert [_one] = AmeriaBankStub.calls("CancelPayment")
      assert {:ok, :succeeded} = AmeriaBank.refund_status(void)

      AmeriaBankStub.refund_code("00")
      AmeriaBankStub.settle(id, %{"OrderStatus" => "2"})

      assert {:ok, _ref} =
               AmeriaBank.refund(
                 an_hour_ago,
                 %{amount: 50_000, currency: "AMD", refunded: 0},
                 "r-p"
               )
    end

    test "an unsettled code is an ordinary error until it is configured" do
      ref = paid(105_000, "live")
      AmeriaBankStub.refund_code("UNSETTLED")

      assert {:error, {:ameriabank, "UNSETTLED", _message}} =
               AmeriaBank.refund(ref, %{amount: 105_000, currency: "AMD", refunded: 0}, "r")
    end
  end

  defp paid(total, mode) do
    with_config(:payment_providers, ameriabank: Keyword.put(config(), :mode, mode))
    key = "order-p-" <> Integer.to_string(System.unique_integer([:positive]))

    {:ok, %{ref: ref}} =
      AmeriaBank.start(%{@order | total_cents: total}, "https://shop.example/r", key)

    [_m, id, _expires] = String.split(ref, ".")

    amount =
      if mode == "test", do: Decimal.new("10.00"), else: Decimal.div(Decimal.new(total), 100)

    AmeriaBankStub.settle(id, %{"OrderStatus" => "2", "Amount" => amount, "Currency" => "051"})
    ref
  end

  defp split(total, cuts) do
    points =
      cuts |> Enum.map(&rem(&1, total)) |> Enum.reject(&(&1 == 0)) |> Enum.uniq() |> Enum.sort()

    edges = [0 | points] ++ [total]
    edges |> Enum.chunk_every(2, 1, :discard) |> Enum.map(fn [a, b] -> b - a end)
  end

  describe "a currency the account takes" do
    @describetag subject: "PaymentProviders.Providers.AmeriaBank.start/taken-currency-sent"

    test "a USD order on a merchant taking AMD and USD is sent as 20 in currency 840" do
      with_config(:payment_providers, ameriabank: Keyword.put(config(), :currencies, "AMD, usd"))
      assert AmeriaBank.currencies() == ["AMD", "USD"]

      order = %{@order | currency: "USD", total_cents: 2000, lines: []}
      assert {:ok, _started} = AmeriaBank.start(order, "https://shop.example/r", "order-c-1")

      assert [%{raw: raw, body: body}] = AmeriaBankStub.calls("InitPayment")
      assert raw =~ ~s("Amount":20.00)
      assert body["Currency"] == "840"
      assert Jason.decode!(body["Opaque"])["c"] == "USD"
    end
  end

  describe "a currency the account does not take" do
    @describetag subject: "PaymentProviders.Providers.AmeriaBank.start/currency-not-taken-refused"

    test "a EUR order on a merchant taking AMD alone is refused before any request" do
      assert AmeriaBank.currencies() == ["AMD"]

      order = %{@order | currency: "EUR", total_cents: 2000, lines: []}

      assert {:error, {:currency, "EUR"}} =
               AmeriaBank.start(order, "https://shop.example/r", "order-c-2")

      assert AmeriaBankStub.calls() == []
    end
  end

  describe "test mode's ten dram" do
    @describetag subject: "PaymentProviders.Providers.AmeriaBank.start/test-mode-sends-ten-amd"

    setup do
      with_config(:payment_providers,
        ameriabank: config() |> Keyword.put(:mode, "test") |> Keyword.put(:currencies, "AMD,USD")
      )

      :ok
    end

    for {currency, total} <- [{"AMD", 730_000}, {"USD", 2000}] do
      test "test mode sends 10 AMD and reports the #{currency} order's own #{total}" do
        order = %{@order | currency: unquote(currency), total_cents: unquote(total), lines: []}
        {:ok, %{ref: ref}} = AmeriaBank.start(order, "https://shop.example/r", "order-c-3")

        assert [%{raw: raw, body: body}] = AmeriaBankStub.calls("InitPayment")
        assert raw =~ ~s("Amount":10.00)
        assert body["Currency"] == "051"

        [_m, id, _expires] = String.split(ref, ".")

        AmeriaBankStub.settle(id, %{
          "OrderStatus" => "2",
          "Amount" => Decimal.new("10.00"),
          "Currency" => "051"
        })

        assert {:ok, %{status: :succeeded, amount: unquote(total), currency: unquote(currency)}} =
                 AmeriaBank.payment(ref)
      end
    end
  end

  defp config, do: PaymentProviders.TestConfig.get_env(:payment_providers, :ameriabank)

  defp orders(ref, total) do
    order = %{id: @order.id, state: :pending, total_cents: total, currency: "AMD"}

    %{
      find: fn "ameriabank", ^ref -> {:ok, order} end,
      get: fn _id -> :error end,
      mark_paid: fn order, _payment -> {:ok, order} end
    }
  end
end
