# periods, proration and one charge per period
defmodule PaymentProviders.RecurringTest do
  # Sync: node_global, app_env -- the fake provider and its :fake switch are shared by the whole run.
  use ExUnit.Case, async: false

  alias PaymentProviders.{Period, Proration, Renewal}
  alias PaymentProviders.Providers.Fake

  @order %{id: "sub-1", attempt: 1, currency: "usd", total_cents: 900, lines: []}

  setup do
    Application.put_env(:payment_providers, :fake, true)
    Fake.reset()
    Fake.reset_clock()

    on_exit(fn ->
      Fake.reset_clock()
      Application.delete_env(:payment_providers, :fake)
    end)

    :ok
  end

  defp at(iso), do: iso |> DateTime.from_iso8601() |> elem(1)

  defp saved_method do
    {:ok, %{ref: ref}} = Fake.start(@order, "/billing/return", "first", save_method: true)
    {:ok, _paid} = Fake.pay(ref)
    {:ok, %{method: method}} = Fake.payment(ref)
    method
  end

  defp charge(method, attempt \\ 1) do
    %{
      id: "charge-1",
      subscription_id: "sub-1",
      period_start: at("2026-02-01T00:00:00Z"),
      attempt: attempt,
      method: method,
      amount: 900,
      currency: "USD",
      ref: nil
    }
  end

  defp recorder, do: fn charge, changes -> {:ok, Map.merge(charge, changes)} end

  describe "periods" do
    test "a month on from the 31st ends on the month's last day" do
      anchor = at("2026-01-31T10:00:00Z")

      assert Period.shift(anchor, 1, "month") == at("2026-02-28T10:00:00Z")
      assert Period.shift(anchor, 2, "month") == at("2026-03-31T10:00:00Z")
      assert Period.shift(anchor, 1, "year") == at("2027-01-31T10:00:00Z")
    end

    test "the following period end is strictly after the given time" do
      anchor = at("2026-01-15T00:00:00Z")

      assert Period.following(anchor, at("2026-01-15T00:00:00Z"), "month") ==
               at("2026-02-15T00:00:00Z")

      assert Period.following(anchor, at("2026-04-20T00:00:00Z"), "month") ==
               at("2026-05-15T00:00:00Z")
    end
  end

  describe "proration" do
    test "an upgrade charges the difference for what is left, never below zero" do
      assert Proration.upgrade(900, 2900, 15, 30) == 1000
      assert Proration.upgrade(2900, 900, 15, 30) == 0
      assert Proration.upgrade(900, 2900, 45, 30) == 2000
    end

    test "a per-member price is for every seat" do
      assert Proration.amount(500, 3, true) == 1500
      assert Proration.amount(500, 3, false) == 500
      assert Proration.amount(500, 0, true) == 500
    end
  end

  describe "the clock" do
    test "moves ahead only while the fake is configured" do
      before = Fake.now()
      assert {:ok, later} = Fake.travel(86_400)
      assert DateTime.diff(later, before) >= 86_400

      Application.delete_env(:payment_providers, :fake)
      assert Fake.travel(60) == {:error, :not_fake}
      assert Fake.clock_offset() == 0
    end

    test "stays at the system's time while a real provider is configured" do
      on_exit(fn ->
        Application.delete_env(:payment_providers, :secret_key)
        Application.delete_env(:payment_providers, :yookassa)
      end)

      for {key, value} <- [
            secret_key: "sk_test_x",
            yookassa: [shop_id: "1", secret_key: "test_x"]
          ] do
        Fake.reset_clock()
        assert {:ok, _later} = Fake.travel(86_400)
        Application.put_env(:payment_providers, key, value)

        assert Fake.clock_offset() == 0
        before = System.system_time(:second)
        now = Fake.now()
        assert DateTime.to_unix(now) in before..System.system_time(:second)
        assert Fake.travel(60) == {:error, :not_fake}

        Application.delete_env(:payment_providers, key)
      end
    end
  end

  describe "renewal" do
    test "the charge's return address reaches the provider" do
      charge = Map.put(charge(saved_method()), :return_url, "https://app.example/billing")

      assert {:paid, _charge} = Renewal.step(Fake, charge, recorder())
      assert [%{return_url: "https://app.example/billing"}] = Fake.charges()
    end

    test "a period is charged once, even when its answer is lost" do
      method = saved_method()
      Fake.fail_next(:charge)

      assert {:error, :timeout} = Renewal.step(Fake, charge(method), recorder())
      assert {:paid, %{ref: ref}} = Renewal.step(Fake, charge(method), recorder())
      assert {:paid, %{ref: ^ref}} = Renewal.step(Fake, charge(method), recorder())
      assert [%{amount: 900}] = Fake.charges()
    end

    @tag scenario: "billing/FR-004/S1"
    test "a charge with a ref is confirmed, not charged again" do
      method = saved_method()
      assert {:paid, paid} = Renewal.step(Fake, charge(method), recorder())
      assert {:paid, _paid} = Renewal.step(Fake, paid, recorder())
      assert length(Fake.charges()) == 1
    end

    test "a recorded charge is never taken again, even after the provider forgets its key" do
      method = saved_method()
      assert {:paid, paid} = Renewal.step(Fake, charge(method), recorder())

      Fake.travel(2 * 86_400)
      assert {:paid, _paid} = Renewal.step(Fake, paid, recorder())
      assert length(Fake.charges()) == 1
    end

    test "a declined charge and one that needs the customer say so" do
      method = saved_method()
      Fake.next_charges(:declined, 1)

      assert {:declined, _charge, "card_declined"} =
               Renewal.step(Fake, charge(method), recorder())

      Fake.next_charges(:requires_action, 1)

      assert {:requires_action, %{status: :requires_action}, "/payments/fake/" <> _ref} =
               Renewal.step(Fake, charge(method, 2), recorder())
    end

    test "a payment for another amount is not paid" do
      assert Renewal.paid_in_full?(%{amount: 900, currency: "usd"}, charge("m"))
      refute Renewal.paid_in_full?(%{amount: 800, currency: "USD"}, charge("m"))
      refute Renewal.paid_in_full?(%{amount: 900, currency: "EUR"}, charge("m"))
      refute Renewal.paid_in_full?(%{amount: nil, currency: nil}, charge("m"))
    end

    @tag :capture_log
    test "a payment taken for another amount is held, neither paid nor declined" do
      method = saved_method()
      assert {:paid, paid} = Renewal.step(Fake, charge(method), recorder())
      other = %{paid | amount: 1000}

      assert {:mismatch, ^other, %{amount: 900}} = Renewal.step(Fake, other, recorder())
      assert length(Fake.charges()) == 1
    end

    test "the subscriber's email reaches the provider, for its receipt" do
      provider = __MODULE__.Asking

      assert {:declined, _charge, "asked"} =
               Renewal.step(
                 provider,
                 Map.put(charge("m"), :email, "payer@example.com"),
                 recorder()
               )

      assert_received {:charged, %{email: "payer@example.com", amount: 900}}
    end

    test "without a payment method nothing is charged" do
      assert {:declined, _charge, "no payment method"} =
               Renewal.step(Fake, charge(nil), recorder())

      assert Fake.charges() == []
    end

    test "retries come a day, then three days later, and never after the lapse" do
      failed = at("2026-02-01T00:00:00Z")
      period_end = at("2026-02-01T00:00:00Z")

      assert Renewal.retry_at(1, failed, period_end) == at("2026-02-02T00:00:00Z")

      assert Renewal.retry_at(2, at("2026-02-02T00:00:00Z"), period_end) ==
               at("2026-02-05T00:00:00Z")

      assert Renewal.retry_at(3, at("2026-02-05T00:00:00Z"), period_end) ==
               Renewal.lapses_at(period_end)

      assert Renewal.lapses_at(period_end) == at("2026-02-08T00:00:00Z")
    end

    test "each period and attempt has its own key" do
      start = at("2026-02-01T00:00:00Z")
      assert Renewal.key("s", start, 1) != Renewal.key("s", start, 2)
      assert Renewal.key("s", start, 1) != Renewal.key("s", at("2026-03-01T00:00:00Z"), 1)
      assert Renewal.key("s", start, 1) == Renewal.key("s", start, 1)
    end
  end

  defmodule Asking do
    def charge(_method, request, _key) do
      send(self(), {:charged, request})
      {:declined, "asked"}
    end
  end
end
