# guards: design/FR-322, an order paid only once Stripe reports its session paid
defmodule AxonnPayments.ConfirmTest do
  use ExUnit.Case, async: false

  alias AxonnPayments.Confirm
  alias AxonnPayments.Fake
  alias AxonnPayments.Stripe

  @order %{id: "order-1", currency: "usd", lines: [%{name: "Mug", unit_cents: 1800, quantity: 2}]}

  setup do
    Fake.reset()
    Application.put_env(:axonn_payments, :secret_key, "sk_test_confirm")
    on_exit(fn -> Application.delete_env(:axonn_payments, :secret_key) end)
    :ok
  end

  defp session! do
    {:ok, %{id: id}} =
      Stripe.create_session(
        @order,
        "https://shop.test/done?session_id={CHECKOUT_SESSION_ID}",
        "https://shop.test/checkout"
      )

    id
  end

  defp recorder do
    me = self()

    fn order_id, _session ->
      send(me, {:marked, order_id})
      {:ok, order_id}
    end
  end

  test "a paid session marks the order Stripe names paid" do
    id = session!()
    Fake.pay(id)

    assert {:ok, :paid, %{"amount_total" => 3600}} = Confirm.confirm(id, recorder())
    assert_received {:marked, "order-1"}
  end

  test "a verified event for an unpaid session leaves the order pending" do
    id = session!()
    {body, _signature} = Fake.event(id, secret: "whsec_x")
    event = Jason.decode!(body) |> put_in(["data", "object", "payment_status"], "paid")

    assert {:ok, :unpaid, _session} = Confirm.event(event, recorder())
    refute_received {:marked, _}
  end

  test "an order already paid counts as paid" do
    id = session!()
    Fake.pay(id)
    stale = %{errors: [%{__struct__: Ash.Error.Changes.StaleRecord}]}

    assert {:ok, :paid, _session} = Confirm.confirm(id, fn _id, _s -> {:error, stale} end)
  end

  test "a paid session naming an order this application does not have is ignored" do
    id = session!()
    Fake.pay(id)
    not_found = %{errors: [%{__struct__: Ash.Error.Query.NotFound}]}

    log =
      ExUnit.CaptureLog.capture_log([level: :info], fn ->
        assert {:ok, :ignored, _session} =
                 Confirm.confirm(id, fn _id, _s -> {:error, not_found} end)

        assert {:ok, :ignored, _session} =
                 Confirm.confirm(id, fn _id, _s -> {:error, :not_found} end)
      end)

    assert log =~ ~s(order "order-1", which this application does not have)

    assert {:error, :boom} = Confirm.confirm(id, fn _id, _s -> {:error, :boom} end)
  end

  test "an event the integration does not handle is ignored" do
    assert {:ok, :ignored} = Confirm.event(%{"type" => "invoice.paid"}, recorder())
  end

  test "without a key nothing reaches Stripe" do
    Application.delete_env(:axonn_payments, :secret_key)
    assert Stripe.mode() == :not_set_up
    assert {:error, :not_set_up} = Confirm.confirm("cs_x", recorder())
  end

  test "an order mixing currencies opens no session" do
    teapot = %{name: "Teapot", unit_cents: 4000, quantity: 1, currency: "eur"}
    mixed = %{@order | id: "order-mixed", lines: [teapot | @order.lines]}

    assert {:error, :mixed_currency} =
             Stripe.create_session(mixed, "https://a.test", "https://a.test")

    assert Fake.sessions() == []

    same = %{mixed | currency: "eur", lines: [teapot]}
    assert {:ok, _session} = Stripe.create_session(same, "https://a.test", "https://a.test")
  end

  test "one idempotency key opens one session" do
    assert session!() == session!()
  end
end
