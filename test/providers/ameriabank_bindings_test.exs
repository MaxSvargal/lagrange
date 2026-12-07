# AmeriaBank renewals from a saved card
defmodule PaymentProviders.Providers.AmeriaBankBindingsTest do
  # Sync: node_global -- MemoryOrderNumbers and the AmeriaBank stub are named processes shared by the whole run.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import PaymentProviders.TestConfig, only: [with_config: 2]

  alias PaymentProviders.{Provider, Renewal}
  alias PaymentProviders.Providers.AmeriaBank
  alias PaymentProviders.Test.{AmeriaBankStub, MemoryOrderNumbers}

  @return "https://shop.example/billing"
  @method "holder-0123456789abcdef0123456789abcdef"

  defmodule Aged do
    @moduledoc false
    def number(key) do
      taken_at = PaymentProviders.TestConfig.get_env(:payment_providers, :aged_taken_at)
      {:ok, :erlang.phash2(key, 1_000_000) + 1, {:existing, taken_at}}
    end

    def renumber(_key), do: {:ok, :rand.uniform(1_000_000)}
  end

  setup do
    AmeriaBankStub.start()
    start_supervised!(MemoryOrderNumbers)

    with_config(:payment_providers,
      ameriabank: [
        client_id: "5a44237f-0000-4000-8000-000000000001",
        username: "merchant",
        password: "s3cr3t-merchant-pass",
        mode: "live",
        bindings: "true",
        binding_gone_codes: ["test-binding-gone"]
      ],
      order_numbers: MemoryOrderNumbers,
      providers: "ameriabank"
    )
  end

  defp charge(period \\ "2026-02-01T00:00:00Z") do
    {:ok, period_start, 0} = DateTime.from_iso8601(period)

    %{
      id: "charge-1",
      subscription_id: "sub-1",
      period_start: period_start,
      attempt: 1,
      method: @method,
      amount: 500_000,
      currency: "AMD",
      ref: nil,
      description: "Pro plan",
      return_url: @return
    }
  end

  defp request(overrides \\ %{}),
    do:
      Map.merge(
        %{
          amount: 500_000,
          currency: "AMD",
          description: "Pro plan",
          reference: "charge-1",
          return_url: @return
        },
        overrides
      )

  defp recorder, do: fn charge, changes -> {:ok, Map.merge(charge, changes)} end

  defp ameriabank(extra),
    do:
      with_config(:payment_providers,
        ameriabank:
          Keyword.merge(
            PaymentProviders.TestConfig.get_env(:payment_providers, :ameriabank),
            extra
          )
      )

  describe "bindings off" do
    test "with bindings off, AmeriaBank does not renew and AMD offers no recurring provider" do
      ameriabank(bindings: nil)

      refute Provider.recurring?(AmeriaBank)
      assert Provider.recurring("AMD") == []
    end

    test "with bindings on, AmeriaBank renews" do
      assert Provider.recurring?(AmeriaBank)
      assert Provider.recurring("AMD") == [AmeriaBank]
    end
  end

  describe "the saved card (D7)" do
    test "a first payment saves the card under a hashed id that holds no part of the key" do
      key = "sub-7d1e5c2a-first"
      order = %{id: "order-1", attempt: 1, currency: "AMD", total_cents: 500_000, lines: []}

      assert {:ok, %{ref: ref}} = AmeriaBank.start(order, @return, key, save_method: true)
      assert [%{body: %{"CardHolderID" => holder}}] = AmeriaBankStub.calls("InitPayment")

      assert holder =~ ~r/^holder-[0-9a-f]{32}$/
      refute holder =~ "7d1e5c2a"
      refute String.contains?(holder, key)

      [_m, id, _expires] = String.split(ref, ".")

      AmeriaBankStub.settle(id, %{
        "OrderStatus" => "2",
        "Amount" => Decimal.new("5000.00"),
        "Currency" => "051",
        "CardHolderID" => holder
      })

      assert {:ok, %{status: :succeeded, method: ^holder}} = AmeriaBank.payment(ref)
    end

    test "a payment without save_method sends no card holder id" do
      order = %{id: "order-2", attempt: 1, currency: "AMD", total_cents: 500_000, lines: []}

      assert {:ok, _started} = AmeriaBank.start(order, @return, "order-2-1")
      assert [%{body: body}] = AmeriaBankStub.calls("InitPayment")
      refute Map.has_key?(body, "CardHolderID")
    end
  end

  describe "the charge answers (D8)" do
    test "retryable codes are errors and every other refusal is a decline" do
      for {code, n} <- Enum.with_index(["0-1", "550", "20", "400", ""]) do
        AmeriaBankStub.binding(%{"ResponseCode" => code, "ResponseMessage" => "Busy"})

        assert {:error, {:ameriabank, ^code, _message}} =
                 AmeriaBank.charge(@method, request(), "retry-#{n}")
      end

      for {code, n} <- Enum.with_index(["0-2006", "05", "0-2007"]) do
        AmeriaBankStub.binding(%{
          "ResponseCode" => code,
          "ResponseMessage" => "Declined by issuer"
        })

        assert {:declined, "Declined by issuer"} =
                 AmeriaBank.charge(@method, request(), "decline-#{n}")
      end
    end

    test "a successful charge sends the saved card, the binding type and the billing page" do
      assert {:ok, ref} = AmeriaBank.charge(@method, request(), "ok-1")
      assert ["l", _payment_id] = String.split(ref, ".")

      assert [%{raw: raw, body: body}] = AmeriaBankStub.calls("MakeBindingPayment")
      assert body["CardHolderID"] == @method
      assert body["BackURL"] == @return
      assert body["PaymentType"] == 6
      assert raw =~ ~s("Amount":5000.00)
    end

    test "a charge without a return address is a wiring error and sends nothing" do
      assert {:error, :return_url_required} =
               AmeriaBank.charge(@method, Map.delete(request(), :return_url), "nourl")

      assert AmeriaBankStub.calls() == []
    end
  end

  describe "a renewal run twice" do
    test "a renewal run twice with a crash between the charge and recording it charges once" do
      assert_raise RuntimeError, fn ->
        Renewal.step(AmeriaBank, charge(), fn _charge, _changes -> raise "crash" end)
      end

      assert {:paid, %{ref: "l." <> _rest}} = Renewal.step(AmeriaBank, charge(), recorder())
      assert [_one] = AmeriaBankStub.calls("MakeBindingPayment")
    end

    test "a lost answer is found by the lookup and not charged again" do
      AmeriaBankStub.drop_after("MakeBindingPayment")
      assert {:error, _lost} = AmeriaBank.charge(@method, request(), "lost-1")

      assert {:ok, ref} = AmeriaBank.charge(@method, request(), "lost-1")
      assert {:ok, %{status: :succeeded, amount: 500_000}} = AmeriaBank.payment(ref)
      assert [_one] = AmeriaBankStub.calls("MakeBindingPayment")
    end

    test "when the lookup fails, the retry charges nothing and the period stays due" do
      AmeriaBankStub.drop_after("MakeBindingPayment")
      assert {:error, _lost} = Renewal.step(AmeriaBank, charge(), recorder())

      AmeriaBankStub.soap(500)

      capture_log(fn ->
        assert {:error, _unknown} = Renewal.step(AmeriaBank, charge(), recorder())
      end)

      assert [_one] = AmeriaBankStub.calls("MakeBindingPayment")
    end

    test "a charge sent six hours after its number is found in the bank's Yerevan time" do
      with_config(:payment_providers,
        order_numbers: Aged,
        aged_taken_at: DateTime.add(DateTime.utc_now(), -6 * 3600, :second)
      )

      assert {:ok, first} = AmeriaBank.charge(@method, request(), "aged-1")
      assert {:ok, again} = AmeriaBank.charge(@method, request(), "aged-1")
      assert payment_id(again) == payment_id(first)
      assert [_one] = AmeriaBankStub.calls("MakeBindingPayment")

      [soap | _rest] =
        AmeriaBankStub.calls()
        |> Enum.filter(&(&1.path =~ "TransactionsInformationService"))

      yerevan =
        DateTime.utc_now() |> DateTime.add(4 * 3600, :second) |> Calendar.strftime("%Y/%m/%d")

      assert soap.raw =~ "<d4p1:EndDate>#{yerevan}"
    end

    test "a transaction list carrying a DTD with an entity is refused and nothing is charged" do
      AmeriaBankStub.drop_after("MakeBindingPayment")
      assert {:error, _lost} = AmeriaBank.charge(@method, request(), "dtd-1")

      AmeriaBankStub.soap(
        ~s(<?xml version="1.0"?><!DOCTYPE s [<!ENTITY e "x">]>) <> AmeriaBankStub.envelope("&e;")
      )

      capture_log(fn ->
        assert {:error, {:ameriabank, :unreadable_transactions}} =
                 AmeriaBank.charge(@method, request(), "dtd-1")
      end)

      assert [_one] = AmeriaBankStub.calls("MakeBindingPayment")
    end

    test "the credentials are escaped in an envelope the bank accepts" do
      ameriabank(password: "a<b&c")
      AmeriaBankStub.drop_after("MakeBindingPayment")
      {:error, _lost} = AmeriaBank.charge(@method, request(), "esc-1")
      {:ok, _found} = AmeriaBank.charge(@method, request(), "esc-1")

      [soap] = Enum.filter(AmeriaBankStub.calls(), &(&1.path =~ "TransactionsInformationService"))
      assert soap.raw =~ "<d4p1:Password>a&lt;b&amp;c</d4p1:Password>"
      refute soap.raw =~ "mustUnderstand"
    end
  end

  describe "a challenged renewal" do
    test "a challenged renewal opens the bank's page for the period under the same card id" do
      AmeriaBankStub.binding(%{"AcsUrl" => "https://acs.example/challenge"})

      assert {:requires_action, %{ref: ref} = pending, url} =
               Renewal.step(AmeriaBank, charge(), recorder())

      assert %URI{host: "services.ameriabank.am", path: "/VPOS/Payments/Pay"} = URI.parse(url)
      assert [%{raw: raw, body: init}] = AmeriaBankStub.calls("InitPayment")
      assert init["CardHolderID"] == @method
      assert init["BackURL"] == @return
      assert raw =~ ~s("Amount":5000.00)

      [_m, id, _expires] = String.split(ref, ".")

      AmeriaBankStub.settle(id, %{
        "OrderStatus" => "2",
        "Amount" => Decimal.new("5000.00"),
        "Currency" => "051"
      })

      assert {:paid, _charge} = Renewal.step(AmeriaBank, pending, recorder())
      assert [_one] = AmeriaBankStub.calls("MakeBindingPayment")

      assert {:paid, _next} = Renewal.step(AmeriaBank, charge("2026-03-01T00:00:00Z"), recorder())

      assert [_first, %{body: %{"CardHolderID" => @method}}] =
               AmeriaBankStub.calls("MakeBindingPayment")
    end
  end

  describe "a card the bank no longer holds" do
    test "a card the bank no longer holds asks for a card and is not charged again" do
      AmeriaBankStub.binding(%{
        "ResponseCode" => "test-binding-gone",
        "ResponseMessage" => "Binding not found"
      })

      capture_log(fn ->
        assert {:requires_action, pending, _url} = Renewal.step(AmeriaBank, charge(), recorder())
        assert {:pending, _waiting} = Renewal.step(AmeriaBank, pending, recorder())
      end)

      assert [_one] = AmeriaBankStub.calls("MakeBindingPayment")
      assert [%{body: %{"CardHolderID" => @method}}] = AmeriaBankStub.calls("InitPayment")
    end
  end

  defp payment_id(ref), do: ref |> String.split(".") |> Enum.at(1)
end
