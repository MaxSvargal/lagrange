# guards: design/FR-334/S5, a fake payment needs no keys and pays nothing in production
defmodule LagrangePayments.Providers.FakeTest do
  # Sync: node_global, app_env -- the fake provider, its :fake switch, the clock offset and the provider keys are shared by the whole run.
  use ExUnit.Case, async: false

  alias LagrangePayments.Provider
  alias LagrangePayments.Providers.Fake

  @order %{id: "order-9", attempt: 1, currency: "usd", total_cents: 1800, lines: []}

  setup do
    Application.put_env(:lagrange_payments, :fake, true)
    Fake.reset()

    on_exit(fn ->
      LagrangePayments.Clock.reset()
      Application.delete_env(:lagrange_payments, :fake)
      Application.delete_env(:lagrange_payments, :secret_key)
    end)

    :ok
  end

  test "a start opens one payment per key on the application's own page" do
    assert {:ok, %{ref: "fake_" <> _ = ref, redirect: redirect}} =
             Fake.start(@order, "https://shop.test/back", "k-1")

    assert redirect == "/payments/fake/" <> ref
    assert {:ok, %{ref: ^ref}} = Fake.start(@order, "https://shop.test/back", "k-1")
    assert {:ok, %{ref: other}} = Fake.start(@order, "https://shop.test/back", "k-2")
    assert other != ref
  end

  test "a payment is pending until paid, then succeeded for the order's total" do
    {:ok, %{ref: ref}} = Fake.start(@order, "https://shop.test/back", "k")

    assert {:ok, %{status: :pending}} = Fake.payment(ref)
    assert {:ok, %{return_url: "https://shop.test/back"}} = Fake.pay(ref)

    assert Fake.payment(ref) ==
             {:ok, %{status: :succeeded, amount: 1800, currency: "USD", order_id: "order-9"}}

    assert {:ok, %{status: :succeeded}} = Fake.cancel(ref)
  end

  test "a canceled payment is never paid" do
    {:ok, %{ref: ref}} = Fake.start(@order, "https://shop.test/back", "k")
    Fake.cancel(ref)
    Fake.pay(ref)
    assert {:ok, %{status: :canceled}} = Fake.payment(ref)
  end

  test "unconfigured, it starts nothing and reports no payment" do
    {:ok, %{ref: ref}} = Fake.start(@order, "https://shop.test/back", "k")
    Fake.pay(ref)
    Application.delete_env(:lagrange_payments, :fake)

    assert Fake.start(@order, "https://shop.test/back", "k2") == {:error, :not_set_up}
    assert Fake.payment(ref) == {:error, :not_set_up}
    assert Fake.get(ref) == :error
  end

  test "a refund is made once per key, only for a paid payment" do
    {:ok, %{ref: ref}} = Fake.start(@order, "https://shop.test/back", "k")
    assert Fake.refund(ref, %{amount: 500, currency: "USD"}, "r-0") == {:error, :not_paid}

    Fake.pay(ref)
    assert {:ok, refund} = Fake.refund(ref, %{amount: 500, currency: "USD"}, "r-0")
    assert {:ok, ^refund} = Fake.refund(ref, %{amount: 500, currency: "USD"}, "r-0")
    assert Fake.refund_status(refund) == {:ok, :succeeded}
  end

  describe "recurring (design/FR-340)" do
    setup do
      {:ok, %{ref: ref}} =
        Fake.start(@order, "https://shop.test/back", "first", save_method: true)

      Fake.pay(ref)
      {:ok, %{method: "fake_pm_" <> _ = method}} = Fake.payment(ref)
      %{method: method}
    end

    test "a saved method is charged once per key, and a key is forgotten after a day", %{
      method: method
    } do
      charge = %{amount: 900, currency: "usd", description: "Pro", reference: "c-1"}
      assert {:ok, ref} = Fake.charge(method, charge, "sub-1")
      assert {:ok, ^ref} = Fake.charge(method, charge, "sub-1")
      assert [%{amount: 900, currency: "USD"}] = Fake.charges()

      LagrangePayments.Clock.travel(25 * 3600)
      assert {:ok, other} = Fake.charge(method, charge, "sub-1")
      assert other != ref
    end

    test "an answer lost on the way still took the payment once", %{method: method} do
      charge = %{amount: 900, currency: "usd", description: "Pro"}
      Fake.fail_next(:charge)
      assert Fake.charge(method, charge, "k") == {:error, :timeout}
      assert {:ok, _ref} = Fake.charge(method, charge, "k")
      assert length(Fake.charges()) == 1
    end

    test "an unknown method is declined and never charged" do
      assert {:declined, _reason} =
               Fake.charge("fake_pm_none", %{amount: 900, currency: "usd"}, "k")

      assert Fake.charges() == []
    end

    test "a payment without saving keeps no method" do
      {:ok, %{ref: ref}} = Fake.start(@order, "https://shop.test/back", "plain")
      Fake.pay(ref)
      assert {:ok, payment} = Fake.payment(ref)
      refute Map.has_key?(payment, :method)
    end
  end

  test "the fake is offered only while no real provider is configured" do
    assert Provider.offered("usd") == [Fake]
    assert Provider.fetch("fake") == {:ok, Fake}

    Application.put_env(:lagrange_payments, :secret_key, "sk_test_fake")
    assert Fake not in Provider.offered("usd")

    Application.delete_env(:lagrange_payments, :secret_key)
    Application.delete_env(:lagrange_payments, :fake)
    assert Provider.offered("usd") == []
  end
end
