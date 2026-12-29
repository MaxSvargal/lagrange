# only a fetched payment for the order's amount marks it paid
defmodule PaymentProviders.NotificationTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias PaymentProviders.Notification

  defmodule Provider do
    @moduledoc false
    def id, do: "test"
    def name, do: "Test"
    def refused_status, do: 400

    def notification("forged", _headers, _ip), do: {:error, :unverified}
    def notification("other", _headers, _ip), do: :ignore
    def notification(ref, _headers, _ip), do: {:ok, ref}

    def payment(ref) do
      case Application.get_env(:payment_providers, :test_payments, %{}) do
        %{^ref => payment} -> {:ok, payment}
        _none -> {:error, :unreachable}
      end
    end
  end

  @order %{id: "o-1", state: :pending, total_cents: 1050, currency: "rub"}

  setup do
    on_exit(fn -> Application.delete_env(:payment_providers, :test_payments) end)
    :ok
  end

  defp payments(map), do: Application.put_env(:payment_providers, :test_payments, map)

  defp orders(known \\ %{"pay-1" => @order}, by_id \\ %{"o-1" => @order}) do
    me = self()

    %{
      find: fn "test", ref -> Map.fetch(known, ref) end,
      get: fn id -> Map.fetch(by_id, id) end,
      mark_paid: fn order, payment ->
        send(me, {:marked, order.id, payment})
        {:ok, order}
      end
    }
  end

  defp notify(body) do
    conn = Plug.Test.conn(:post, "/payments/test/webhook", body)
    Notification.handle(Provider, Plug.Conn.assign(conn, :raw_body, body), orders())
  end

  @tag scenario: "billing/FR-1958/S3"
  test "billing/FR-1958/S3: a body no parser read, such as text/plain, is read for the provider" do
    payments(%{"pay-1" => %{status: :succeeded, amount: 1050, currency: "RUB", order_id: "o-1"}})

    conn =
      Plug.Test.conn(:post, "/billing/webhooks/test", "pay-1")
      |> Plug.Conn.put_req_header("content-type", "text/plain")

    assert Notification.handle(Provider, conn, orders()) == {200, :paid}
  end

  test "a notification for a payment the provider says is pending marks nothing paid" do
    payments(%{"pay-1" => %{status: :pending, amount: 1050, currency: "RUB"}})

    assert notify("pay-1") == {200, :unpaid}
    refute_received {:marked, _, _}
  end

  test "a succeeded payment for the order's amount and currency marks it paid" do
    payments(%{"pay-1" => %{status: :succeeded, amount: 1050, currency: "RUB", order_id: "o-1"}})

    assert notify("pay-1") == {200, :paid}
    assert_received {:marked, "o-1", %{provider: "test", ref: "pay-1"}}
  end

  test "a succeeded payment for less than the total is logged with both amounts and not paid" do
    payments(%{"pay-1" => %{status: :succeeded, amount: 500, currency: "RUB"}})

    log = capture_log(fn -> assert notify("pay-1") == {200, :mismatch} end)

    assert log =~ "500"
    assert log =~ "1050"
    refute_received {:marked, _, _}
  end

  test "a succeeded payment in another currency or for another order is not paid" do
    payments(%{
      "pay-1" => %{status: :succeeded, amount: 1050, currency: "USD"},
      "pay-2" => %{status: :succeeded, amount: 1050, currency: "RUB", order_id: "o-2"}
    })

    capture_log(fn ->
      assert notify("pay-1") == {200, :mismatch}

      assert Notification.confirm(Provider, "pay-2", orders(%{"pay-2" => @order})) ==
               {:ok, :mismatch}
    end)

    refute_received {:marked, _, _}
  end

  test "an amount the provider gives as nothing never matches" do
    refute Notification.matches?(%{status: :succeeded, amount: nil, currency: "RUB"}, @order)
  end

  @tag scenario: "billing/FR-002/S3"
  test "an unverified notification is refused with the provider's status and fetches nothing" do
    payments(%{"forged" => %{status: :succeeded, amount: 1050, currency: "RUB"}})

    capture_log(fn -> assert notify("forged") == {400, {:error, :unverified}} end)
    refute_received {:marked, _, _}
  end

  test "a payment that cannot be fetched is answered 500 so the provider sends it again" do
    payments(%{})

    capture_log(fn -> assert {500, {:error, :unreachable}} = notify("pay-1") end)
  end

  test "a notification the provider does not take is answered 200" do
    assert notify("other") == {200, :ignored}
  end

  test "a payment of no order of this application changes nothing" do
    payments(%{
      "elsewhere" => %{status: :succeeded, amount: 1050, currency: "RUB", order_id: "x"}
    })

    assert notify("elsewhere") == {200, :ignored}
    assert notify("unknown") == {200, :ignored}
    refute_received {:marked, _, _}
  end

  test "an earlier attempt's payment pays its order while it is pending" do
    payments(%{"old" => %{status: :succeeded, amount: 1050, currency: "RUB", order_id: "o-1"}})

    assert notify("old") == {200, :paid}
    assert_received {:marked, "o-1", %{ref: "old"}}
  end

  test "an earlier attempt's payment for a paid order is logged for a refund" do
    paid = %{@order | state: :paid} |> Map.merge(%{provider: "test", provider_ref: "pay-1"})
    payments(%{"old" => %{status: :succeeded, amount: 1050, currency: "RUB", order_id: "o-1"}})

    log =
      capture_log(fn ->
        conn = Plug.Test.conn(:post, "/", "old") |> Plug.Conn.assign(:raw_body, "old")

        assert Notification.handle(Provider, conn, orders(%{}, %{"o-1" => paid})) ==
                 {200, :ignored}
      end)

    assert log =~ "refund one of them"
    refute_received {:marked, _, _}
  end

  test "an earlier attempt's payment of another amount for a paid order is logged too" do
    paid = %{@order | state: :paid} |> Map.merge(%{provider: "test", provider_ref: "pay-1"})
    payments(%{"old" => %{status: :succeeded, amount: 900, currency: "RUB", order_id: "o-1"}})

    log =
      capture_log(fn ->
        conn = Plug.Test.conn(:post, "/", "old") |> Plug.Conn.assign(:raw_body, "old")

        assert Notification.handle(Provider, conn, orders(%{}, %{"o-1" => paid})) ==
                 {200, :ignored}
      end)

    assert log =~ "payment old took 900 RUB for order o-1"
    assert log =~ "refund one of them"
    refute_received {:marked, _, _}
  end

  test "an order another confirmation already paid counts as paid" do
    payments(%{"pay-1" => %{status: :succeeded, amount: 1050, currency: "RUB"}})
    stale = %{orders() | mark_paid: fn _order, _payment -> {:error, :stale} end}

    assert Notification.confirm(Provider, "pay-1", stale) == {:ok, :paid}
  end
end
