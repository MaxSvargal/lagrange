defmodule MyAppWeb.CheckoutTest do
  use ExUnit.Case, async: false

  import Phoenix.ConnTest
  import Plug.Conn, only: [put_req_header: 3]
  import LagrangeTestKit.ConnCase, only: [as_owner: 2]

  alias PaymentProviders.Fake

  @endpoint MyAppWeb.Endpoint
  @lines [%{"name" => "Enamel Mug", "unit_cents" => 1800, "quantity" => 2, "currency" => "usd"}]

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(MyApp.Repo)
    Ecto.Adapters.SQL.Sandbox.mode(MyApp.Repo, {:shared, self()})
    Application.put_env(:payment_providers, :secret_key, "sk_test_application")
    on_exit(fn -> Application.delete_env(:payment_providers, :secret_key) end)
    :ok
  end

  defp token(lines \\ @lines) do
    html =
      build_conn()
      |> init_test_session(checkout_lines: lines)
      |> get("/checkout")
      |> html_response(200)

    [input] = Regex.run(~r/<input[^>]*name="checkout"[^>]*>/, html)
    [_, token] = Regex.run(~r/value="([^"]+)"/, input)
    token
  end

  defp submit(token, params \\ %{}) do
    build_conn()
    |> init_test_session(checkout_lines: @lines)
    |> post("/checkout", Map.merge(%{"checkout" => token}, params))
  end

  defp checkout! do
    assert "https://checkout.stripe.com/" <> _ = token() |> submit() |> redirected_to(302)
    List.last(Fake.sessions())
  end

  defp order(session_id) do
    %{rows: [[state, paid_at]]} =
      MyApp.Repo.query!(
        "select state, paid_at from orders where stripe_session_id = $1",
        [session_id]
      )

    {state, paid_at}
  end

  defp order_id(session_id) do
    %{rows: [[id]]} =
      MyApp.Repo.query!("select id::text from orders where provider_ref = $1", [session_id])

    id
  end

  defp webhook(body, signature, path \\ "/webhooks/stripe") do
    build_conn()
    |> put_req_header("content-type", "application/json")
    |> put_req_header("stripe-signature", signature)
    |> post(path, body)
  end

  test "the checkout says a test key takes no real payment" do
    html =
      build_conn()
      |> init_test_session(checkout_lines: @lines)
      |> get("/checkout")
      |> html_response(200)

    assert html =~ "no real payment is taken"
    assert html =~ "$36.00"
    assert html =~ ~s(name="provider")
  end

  test "without a key the checkout says payments are not set up and keeps the order" do
    Application.delete_env(:payment_providers, :secret_key)
    conn = build_conn() |> init_test_session(checkout_lines: @lines) |> post("/checkout")

    assert redirected_to(conn, 302) == "/checkout"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "not set up"
    assert %{rows: [[1]]} = MyApp.Repo.query!("select count(*) from orders")
  end

  test "the order records the provider and the payment it opened" do
    session = checkout!()

    ref = session["id"]

    assert %{rows: [["stripe", ^ref, ^ref]]} =
             MyApp.Repo.query!("select provider, provider_ref, stripe_session_id from orders")
  end

  test "a checkout form submitted twice opens one payment for one order" do
    token = token()
    first = token |> submit() |> redirected_to(302)
    second = token |> submit() |> redirected_to(302)

    assert first == second
    assert %{rows: [[id]]} = MyApp.Repo.query!("select id::text from orders")
    assert Enum.count(Fake.sessions(), &(&1["client_reference_id"] == id)) == 1
  end

  test "a paid session's return page marks the order paid" do
    session = checkout!()
    Fake.pay(session["id"])

    html =
      build_conn()
      |> get("/order-confirmation?order=" <> order_id(session["id"]))
      |> html_response(200)

    assert html =~ "Your order is paid"
    assert {"paid", %NaiveDateTime{}} = order(session["id"])
  end

  test "an unpaid session's return page leaves the order pending" do
    session = checkout!()

    html =
      build_conn()
      |> get("/order-confirmation?order=" <> order_id(session["id"]))
      |> html_response(200)

    assert html =~ "did not complete"
    assert {"pending", nil} = order(session["id"])
  end

  test "a return page that names the session still confirms the order" do
    session = checkout!()
    Fake.pay(session["id"])

    html =
      build_conn() |> get("/order-confirmation?session_id=#{session["id"]}") |> html_response(200)

    assert html =~ "Your order is paid"
    assert {"paid", %NaiveDateTime{}} = order(session["id"])
  end

  test "a signed webhook event pays the order after the shopper left, on either path" do
    for path <- ["/webhooks/stripe", "/payments/stripe/webhook"] do
      session = checkout!()
      Fake.pay(session["id"])
      {body, signature} = Fake.event(session["id"])

      assert webhook(body, signature, path) |> response(200)
      assert {"paid", %NaiveDateTime{}} = order(session["id"])
    end
  end

  test "the webhook and the return page confirming one order write one paid_at" do
    session = checkout!()
    Fake.pay(session["id"])
    {body, signature} = Fake.event(session["id"])

    assert webhook(body, signature) |> response(200)
    {"paid", paid_at} = order(session["id"])

    assert build_conn()
           |> get("/order-confirmation?session_id=#{session["id"]}")
           |> html_response(200) =~ "Your order is paid"

    assert {"paid", ^paid_at} = order(session["id"])
  end

  test "a forged signature is answered 400 and changes no order" do
    session = checkout!()
    Fake.pay(session["id"])
    {body, _signature} = Fake.event(session["id"])
    {_body, forged} = Fake.event(session["id"], secret: "whsec_forged")

    assert webhook(body, forged) |> response(400)
    assert {"pending", nil} = order(session["id"])
  end

  test "a cart mixing currencies is not charged, and the checkout says why" do
    lines = [
      hd(@lines),
      %{"name" => "Teapot", "unit_cents" => 4000, "quantity" => 1, "currency" => "eur"}
    ]

    html =
      build_conn()
      |> init_test_session(checkout_lines: lines)
      |> get("/checkout")
      |> html_response(200)

    assert html =~ "more than one currency"
    refute html =~ ~s(action="/checkout")

    sessions = length(Fake.sessions())
    conn = build_conn() |> init_test_session(checkout_lines: lines) |> post("/checkout")
    assert redirected_to(conn, 302) == "/checkout"
    assert length(Fake.sessions()) == sessions
    assert %{rows: [[0]]} = MyApp.Repo.query!("select count(*) from orders")
  end

  test "a paid session for another application's order is answered 200 and changes nothing" do
    for order_id <- [Ecto.UUID.generate(), "another-app-order-7"] do
      {:ok, %{id: id}} =
        PaymentProviders.Stripe.create_session(
          %{
            id: order_id,
            currency: "usd",
            lines: [%{name: "Elsewhere", unit_cents: 500, quantity: 1}]
          },
          "https://elsewhere.test/done",
          "https://elsewhere.test/checkout"
        )

      Fake.pay(id)
      {body, signature} = Fake.event(id)

      assert webhook(body, signature) |> response(200)
    end

    assert %{rows: [[0]]} = MyApp.Repo.query!("select count(*) from orders")
  end

  test "without keys the fake provider's page pays the order, and a canceled one is not paid" do
    Application.delete_env(:payment_providers, :secret_key)
    Application.put_env(:payment_providers, :fake, true)
    on_exit(fn -> Application.delete_env(:payment_providers, :fake) end)

    for {outcome, state, says} <- [
          {"cancel", "pending", "did not complete"},
          {"pay", "paid", "Your order is paid"}
        ] do
      "/payments/fake/" <> ref = token() |> submit() |> redirected_to(302)
      assert build_conn() |> get("/payments/fake/" <> ref) |> html_response(200) =~ "Pay"

      back =
        build_conn()
        |> post("/payments/fake/" <> ref, %{"outcome" => outcome})
        |> redirected_to(302)

      assert build_conn() |> get(back) |> html_response(200) =~ says

      assert %{rows: [[^state]]} =
               MyApp.Repo.query!("select state from orders where provider_ref = $1", [ref])
    end
  end

  test "a notification for a provider the application does not have is answered 404" do
    conn =
      build_conn()
      |> put_req_header("content-type", "application/json")
      |> post("/payments/nobody/webhook", "{}")

    assert conn.status == 404
  end

  test "the owner refunds part of a paid order once, and never more than is left" do
    session = checkout!()
    Fake.pay(session["id"])
    id = order_id(session["id"])
    build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200)
    owner = fn -> as_owner(build_conn(), :my_app) end

    for _press <- 1..2 do
      assert owner.()
             |> post("/owner/orders/#{id}/refund", %{"amount" => "5,00", "n" => "0"})
             |> redirected_to(302)
    end

    intent = Fake.session(session["id"])["payment_intent"]
    assert [%{"amount" => 500}] = Enum.filter(Fake.refunds(), &(&1["payment_intent"] == intent))

    conn = owner.() |> post("/owner/orders/#{id}/refund", %{"amount" => "31.01", "n" => "1"})
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "left to refund"

    assert %{rows: [[500, "succeeded"]]} =
             MyApp.Repo.query!(
               "select amount_cents, state from order_refunds where order_id::text = $1",
               [id]
             )

    assert owner.() |> get("/owner/orders") |> html_response(200) =~
             ~r/class="refunded"[^>]*>\s*Refunded \$5\.00/
  end

  test "a refund Stripe answers 409 or 429 to stays pending and is counted once made" do
    session = checkout!()
    Fake.pay(session["id"])
    id = order_id(session["id"])
    build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200)
    owner = fn -> as_owner(build_conn(), :my_app) end

    for {status, n} <- [{409, 0}, {429, 1}] do
      Fake.answer_next_refund(status)

      assert owner.()
             |> post("/owner/orders/#{id}/refund", %{"amount" => "5,00", "n" => "#{n}"})
             |> redirected_to(302)

      assert owner.() |> get("/owner/orders") |> html_response(200)
    end

    intent = Fake.session(session["id"])["payment_intent"]

    assert [%{"amount" => 500}, %{"amount" => 500}] =
             Enum.filter(Fake.refunds(), &(&1["payment_intent"] == intent))

    assert %{rows: [["succeeded"], ["succeeded"]]} =
             MyApp.Repo.query!(
               "select state from order_refunds where order_id::text = $1 order by n",
               [id]
             )
  end

  defp fake_provider! do
    Application.delete_env(:payment_providers, :secret_key)
    Application.put_env(:payment_providers, :fake, true)
    on_exit(fn -> Application.delete_env(:payment_providers, :fake) end)
    "/payments/fake/" <> ref = token() |> submit() |> redirected_to(302)
    ref
  end

  defp checks(ref) do
    %{rows: [[id, state, paid_at, started_at, next_check_at]]} =
      MyApp.Repo.query!(
        "select id::text, state, paid_at, payment_started_at, next_check_at from orders where provider_ref = $1",
        [ref]
      )

    %{
      id: id,
      state: state,
      paid_at: paid_at,
      started_at: started_at,
      next_check_at: next_check_at
    }
  end

  defp utc(%NaiveDateTime{} = at), do: DateTime.from_naive!(at, "Etc/UTC")

  test "a payment still started reads as being confirmed, and the sweep pays it once" do
    ref = fake_provider!()
    %{id: id} = checks(ref)

    html = build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200)
    assert html =~ "Your payment is being confirmed. This page updates by itself."
    assert html =~ ~s(http-equiv="refresh")
    refute html =~ "Back to checkout"

    {:ok, _paid} = PaymentProviders.Providers.Fake.pay(ref)
    assert :ok = MyApp.Payments.reconfirm_due(DateTime.add(DateTime.utc_now(), 120, :second))
    assert %{state: "paid", paid_at: %NaiveDateTime{} = paid_at, next_check_at: nil} = checks(ref)

    assert build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200) =~
             "Your order is paid"

    assert %{paid_at: ^paid_at} = checks(ref)
  end

  test "an abandoned payment is asked at most hourly and never after 25 hours" do
    ref = fake_provider!()
    %{started_at: started_at, next_check_at: first} = checks(ref)
    started_at = utc(started_at)
    assert DateTime.diff(utc(first), started_at) == 60

    times =
      Stream.unfold(utc(first), fn
        nil ->
          nil

        at ->
          :ok = MyApp.Payments.reconfirm_due(at)
          next = checks(ref).next_check_at
          {at, next && utc(next)}
      end)
      |> Enum.take(100)

    assert length(times) < 100
    assert times == Enum.sort(times, DateTime)
    assert Enum.all?(Enum.zip(times, tl(times)), fn {a, b} -> DateTime.diff(b, a) <= 3600 end)
    assert DateTime.diff(List.last(times), started_at) <= 25 * 3600
    assert DateTime.diff(List.last(times), started_at) > 24 * 3600
    assert %{state: "pending", next_check_at: nil} = checks(ref)
  end

  test "an order number is one per key, and a renumbered key gets one no key held" do
    numbers = MyApp.Payments.OrderNumbers
    {:ok, n, :new} = numbers.number("order-a-1")
    assert {:ok, ^n, {:existing, %DateTime{}}} = numbers.number("order-a-1")
    {:ok, m, :new} = numbers.number("order-b-1")
    assert m != n
    {:ok, r} = numbers.renumber("order-a-1")
    assert r not in [n, m]
    assert {:ok, ^r, {:existing, _taken}} = numbers.number("order-a-1")

    taken =
      1..20
      |> Enum.map(fn _ -> Task.async(fn -> numbers.number("order-c-1") end) end)
      |> Enum.map(&Task.await/1)

    assert [{:ok, c, _}] = Enum.uniq_by(taken, fn {:ok, number, _} -> number end)
    assert c not in [n, m, r]
  end

  test "a refund waits for the one before it to be sent" do
    session = checkout!()
    Fake.pay(session["id"])
    id = order_id(session["id"])
    build_conn() |> get("/order-confirmation?order=" <> id) |> html_response(200)
    owner = fn -> as_owner(build_conn(), :my_app) end
    intent = Fake.session(session["id"])["payment_intent"]

    Fake.answer_next_refund(409)
    owner.() |> post("/owner/orders/#{id}/refund", %{"amount" => "5,00", "n" => "0"})
    conn = owner.() |> post("/owner/orders/#{id}/refund", %{"amount" => "5,00", "n" => "1"})

    assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "once the previous one is"
    assert [%{"amount" => 500}] = Enum.filter(Fake.refunds(), &(&1["payment_intent"] == intent))

    assert owner.() |> get("/owner/orders") |> html_response(200)
    assert [_first, _second] = Enum.filter(Fake.refunds(), &(&1["payment_intent"] == intent))

    assert %{rows: [["succeeded"], ["succeeded"]]} =
             MyApp.Repo.query!(
               "select state from order_refunds where order_id::text = $1 order by n",
               [id]
             )
  end

  test "the payments page names each provider's secrets and exact notification address" do
    html =
      build_conn()
      |> as_owner(:my_app)
      |> put_req_header("x-forwarded-proto", "https")
      |> put_req_header("x-forwarded-host", "shop.example.com")
      |> get("/owner/payments")
      |> html_response(200)

    assert html =~ "https://shop.example.com/payments/yookassa/webhook"
    assert html =~ "https://shop.example.com/payments/stripe/webhook"
    assert html =~ "YOOKASSA_SECRET_KEY"
    assert html =~ "confirmed only when the buyer returns"
    refute html =~ "sk_test_application"
  end

  test "the owner reads orders, their provider and their state" do
    checkout!()

    html =
      build_conn()
      |> as_owner(:my_app)
      |> get("/owner/orders")
      |> html_response(200)

    assert html =~ "Enamel Mug × 2"
    assert html =~ "pending"
    assert html =~ "stripe"
  end
end
