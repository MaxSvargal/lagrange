defmodule PaymentProviders.Fake.Checkout do
  @moduledoc """
  The page Stripe Checkout shows for an `PaymentProviders.Fake` session, as a
  plug any HTTP server can serve: `PaymentProviders.Fake.checkout_at/1` names
  where, and the sessions' `url` points there.

  As in Stripe's test mode, card `4242 4242 4242 4242` pays and
  `4000 0000 0000 0002` is declined; US bank account `000123456789`
  completes the session with its payment processing, until
  `PaymentProviders.Fake.settle/1`. Either redirects to the `success_url` and
  delivers `checkout.session.completed` behind it
  (`PaymentProviders.Fake.deliver/2`); Back returns to its `cancel_url`.
  """
  @moduledoc tier: :public

  @behaviour Plug

  import Plug.Conn

  alias PaymentProviders.{Fake, Money}

  @paying "4242424242424242"
  @declined "4000000000000002"
  @debited "000123456789"

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: "GET", path_info: ["c", "pay", id]} = conn, _opts) do
    case Fake.session(id) do
      nil -> send_resp(conn, 404, "No such checkout session.")
      %{"status" => "complete"} = session -> redirect(conn, session["success_url"])
      session -> page(conn, 200, session, nil)
    end
  end

  def call(%Plug.Conn{method: "POST", path_info: ["c", "pay", id]} = conn, _opts) do
    {:ok, body, conn} = read_body(conn)
    form = Plug.Conn.Query.decode(body)
    digits = fn field -> form |> Map.get(field, "") |> String.replace(~r/\D/, "") end

    case {Fake.session(id), form["method"], digits.(form["method"] || "card")} do
      {nil, _method, _number} -> send_resp(conn, 404, "No such checkout session.")
      {session, "account", @debited} -> completed(conn, Fake.process(session["id"]))
      {session, "account", _other} -> page(conn, 400, session, "Your account number is invalid.")
      {session, _card, @paying} -> completed(conn, Fake.pay(session["id"]))
      {session, _card, @declined} -> page(conn, 402, session, "Your card was declined.")
      {session, _card, _other} -> page(conn, 400, session, "Your card number is invalid.")
    end
  end

  def call(conn, _opts), do: send_resp(conn, 404, "Not found.")

  defp completed(conn, session) do
    conn = redirect(conn, session["success_url"])
    Fake.deliver(session["id"], "checkout.session.completed")
    conn
  end

  defp redirect(conn, url) do
    conn |> put_resp_header("location", url) |> send_resp(303, "")
  end

  defp page(conn, status, session, error) do
    currency = session["currency"] || "usd"

    amount =
      "#{Money.normalize(currency)} #{Money.to_decimal_string(session["amount_total"] || 0, currency)}"

    conn
    |> put_resp_content_type("text/html")
    |> send_resp(status, html(session, amount, error))
  end

  defp html(session, amount, error) do
    """
    <!doctype html>
    <html lang="en">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Checkout</title>
    <style>
      body { margin: 0; font: 15px/1.5 system-ui, sans-serif; color: #1a1f36; background: #fff; }
      main { display: grid; gap: 32px; max-width: 920px; margin: 0 auto; padding: 32px 16px; }
      @media (min-width: 760px) { main { grid-template-columns: 1fr 1fr; padding-top: 64px; } }
      .badge { display: inline-block; padding: 2px 6px; border-radius: 4px; background: #ffde92; color: #a04100; font-size: 12px; font-weight: 600; }
      .amount { font-size: 36px; font-weight: 600; margin: 8px 0; }
      label { display: grid; gap: 4px; margin-bottom: 12px; color: #3c4257; }
      input { font: inherit; padding: 10px 12px; border: 1px solid #e0e0e0; border-radius: 6px; }
      button { width: 100%; font: inherit; font-weight: 600; padding: 12px; border: 0; border-radius: 6px; background: #0074d4; color: #fff; cursor: pointer; }
      .error { color: #df1b41; margin: 0 0 12px; }
      details { margin-top: 24px; } summary { cursor: pointer; margin-bottom: 12px; }
      a { color: #6b7385; }
    </style>
    </head>
    <body>
    <main>
      <section>
        <a id="checkout-back" href="#{escape(session["cancel_url"])}">&larr; Back</a>
        <p><span class="badge">TEST MODE</span></p>
        <p>Pay</p>
        <p id="checkout-amount" class="amount">#{escape(amount)}</p>
      </section>
      <section>
        #{if error, do: ~s(<p id="checkout-error" class="error" role="alert">#{escape(error)}</p>), else: ""}
        <form id="checkout-card" method="post" action="/c/pay/#{escape(session["id"])}">
          <input type="hidden" name="method" value="card">
          <label>Card information
            <input id="checkout-card-number" name="card" inputmode="numeric" autocomplete="cc-number" placeholder="1234 1234 1234 1234">
          </label>
          <label>Expiry <input name="expiry" placeholder="MM / YY" autocomplete="cc-exp"></label>
          <label>CVC <input name="cvc" placeholder="CVC" autocomplete="cc-csc"></label>
          <button id="checkout-submit" type="submit">Pay</button>
        </form>
        <details id="checkout-bank">
          <summary>US bank account</summary>
          <form method="post" action="/c/pay/#{escape(session["id"])}">
            <input type="hidden" name="method" value="account">
            <label>Routing number <input name="routing" inputmode="numeric" placeholder="110000000"></label>
            <label>Account number
              <input id="checkout-account-number" name="account" inputmode="numeric" placeholder="000123456789">
            </label>
            <button id="checkout-bank-submit" type="submit">Pay by bank</button>
          </form>
        </details>
      </section>
    </main>
    </body>
    </html>
    """
  end

  defp escape(nil), do: ""
  defp escape(value), do: value |> to_string() |> Plug.HTML.html_escape()
end
