# guards: design/FR-334, the Fake's hosted page behaves as Stripe Checkout's
defmodule LagrangePayments.Fake.CheckoutTest do
  # Sync: node_global, app_env -- LagrangePayments.Fake and the provider keys are shared by the whole run.
  use ExUnit.Case, async: false

  import Plug.Test

  alias LagrangePayments.Fake
  alias LagrangePayments.Fake.Checkout
  alias LagrangePayments.Providers.Stripe

  @order %{
    id: "order-9",
    attempt: 1,
    currency: "USD",
    total_cents: 2000,
    lines: [%{name: "Pro", unit_cents: 2000, quantity: 1}]
  }

  setup do
    Fake.reset()

    LagrangeTestKit.State.global_config(:lagrange_payments,
      req_options: [plug: Fake],
      secret_key: "sk_test_checkout",
      webhook_secret: "whsec_test_checkout"
    )

    Fake.checkout_at("http://pay.test")

    {:ok, %{ref: ref, redirect: redirect}} =
      Stripe.start(@order, "https://shop.test/back", LagrangePayments.Provider.key(@order))

    %{ref: ref, path: URI.parse(redirect).path, redirect: redirect}
  end

  defp pay(path, card),
    do: conn(:post, path, "card=#{URI.encode_www_form(card)}") |> put_form() |> Checkout.call([])

  defp put_form(conn),
    do: Plug.Conn.put_req_header(conn, "content-type", "application/x-www-form-urlencoded")

  test "the session's page shows the amount in test mode", %{path: path, redirect: redirect} do
    assert redirect =~ "http://pay.test/c/pay/cs_test_fake_"
    conn = Checkout.call(conn(:get, path), [])

    assert conn.status == 200
    assert conn.resp_body =~ "USD 20.00"
    assert conn.resp_body =~ "TEST MODE"
    assert conn.resp_body =~ ~s(href="https://shop.test/back")
  end

  test "a declined card leaves the session unpaid", %{ref: ref, path: path} do
    conn = pay(path, "4000 0000 0000 0002")

    assert conn.status == 402
    assert conn.resp_body =~ "Your card was declined."
    assert Fake.session(ref)["payment_status"] == "unpaid"
  end

  test "4242 pays the session and returns to its success page", %{ref: ref, path: path} do
    conn = pay(path, "4242 4242 4242 4242")

    assert conn.status == 303
    assert Plug.Conn.get_resp_header(conn, "location") == ["https://shop.test/back"]
    assert %{"payment_status" => "paid", "status" => "complete"} = Fake.session(ref)
    assert {:ok, %{status: :succeeded}} = Stripe.payment(ref)
  end

  test "a bank debit completes the session processing, and settling pays it", %{
    ref: ref,
    path: path
  } do
    conn =
      conn(:post, path, "method=account&account=000123456789")
      |> put_form()
      |> Checkout.call([])

    assert conn.status == 303
    assert %{"payment_status" => "unpaid", "status" => "complete"} = Fake.session(ref)
    assert {:ok, %{status: :pending}} = Stripe.payment(ref)

    Fake.settle(ref)

    assert {:ok, %{status: :succeeded}} = Stripe.payment(ref)
  end
end
