defmodule LagrangePayments.Fake do
  @moduledoc """
  Stripe for an application's tests, as a plug `Req` sends requests to:
  `config :lagrange_payments, req_options: [plug: LagrangePayments.Fake]`.

  It answers `POST /v1/checkout/sessions` (one session per idempotency key)
  and `GET /v1/checkout/sessions/:id`. A session is `"unpaid"` until
  `pay/1`, or until it is paid on `LagrangePayments.Fake.Checkout`, its
  hosted page; `event/2` is the signed webhook request Stripe would then
  send, and `deliver/2` posts it to the address `deliver_to/1` names, in
  the background, as Stripe does. A session paid by
  bank debit is `"complete"` but `"unpaid"` after `process/1`, until
  `settle/1` pays it and delivers `checkout.session.async_payment_succeeded`.
  `POST /v1/refunds` refunds a paid session's payment intent once per
  idempotency key, `"succeeded"` at once, and `GET /v1/refunds/:id` reads
  it; `refunds/0` lists them and `answer_next_refund/1` fails the next. A
  session created with `customer_creation=always` saves a customer and card
  when paid, which `POST /v1/payment_intents` charges off-session once per
  idempotency key; `decline_next/1` makes the next such charge fail.
  Sessions are shared by every process of the test run; `reset/0` forgets
  them.
  """
  @moduledoc tier: :public

  @behaviour Plug

  import Plug.Conn

  @table __MODULE__

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: "POST", path_info: ["v1", "checkout", "sessions"]} = conn, _opts) do
    {:ok, body, conn} = read_body(conn)
    form = Plug.Conn.Query.decode(body)
    key = conn |> get_req_header("idempotency-key") |> List.first()

    session =
      case key && lookup({:key, key}) do
        id when is_binary(id) -> session(id)
        _new -> create(form, key)
      end

    json(conn, 200, session)
  end

  def call(%Plug.Conn{method: "GET", path_info: ["v1", "checkout", "sessions", id]} = conn, _opts) do
    case session(id) do
      nil -> json(conn, 404, %{"error" => %{"type" => "invalid_request_error"}})
      session -> json(conn, 200, session)
    end
  end

  def call(%Plug.Conn{method: "POST", path_info: ["v1", "refunds"]} = conn, _opts) do
    {:ok, body, conn} = read_body(conn)
    form = Plug.Conn.Query.decode(body)
    key = conn |> get_req_header("idempotency-key") |> List.first()

    case take(:refund_answer) do
      nil ->
        json(conn, 200, refund(form, key))

      409 ->
        refund(form, key)
        json(conn, 409, %{"error" => %{"type" => "idempotency_error"}})

      status ->
        json(conn, status, %{"error" => %{"type" => "api_error"}})
    end
  end

  def call(%Plug.Conn{method: "GET", path_info: ["v1", "refunds", id]} = conn, _opts) do
    case lookup({:refund, id}) do
      nil -> json(conn, 404, %{"error" => %{"type" => "invalid_request_error"}})
      refund -> json(conn, 200, refund)
    end
  end

  def call(%Plug.Conn{method: "POST", path_info: ["v1", "payment_intents"]} = conn, _opts) do
    {:ok, body, conn} = read_body(conn)
    form = Plug.Conn.Query.decode(body)
    key = conn |> get_req_header("idempotency-key") |> List.first()

    {status, answer} =
      case key && lookup({:intent_key, key}) do
        {_status, _answer} = remembered -> remembered
        _new -> create_intent(form, key)
      end

    json(conn, status, answer)
  end

  def call(%Plug.Conn{method: "GET", path_info: ["v1", "payment_intents", id]} = conn, _opts) do
    case lookup({:intent, id}) do
      nil -> json(conn, 404, %{"error" => %{"type" => "invalid_request_error"}})
      intent -> json(conn, 200, intent)
    end
  end

  def call(conn, _opts), do: json(conn, 404, %{"error" => %{"type" => "invalid_request_error"}})

  @doc """
  Makes the next off-session PaymentIntent fail with Stripe's 402 `code`:
  `"card_declined"`, or `"authentication_required"` when the bank wants
  the customer.
  """
  @spec decline_next(String.t()) :: :ok
  def decline_next(code) when is_binary(code) do
    :ets.insert(table(), {:decline, code})
    :ok
  end

  @doc "Every PaymentIntent, oldest first."
  @spec intents() :: [map()]
  def intents do
    table()
    |> :ets.match({{:intent, :_}, :"$1"})
    |> List.flatten()
    |> Enum.sort_by(& &1["created"])
  end

  defp create_intent(form, key) do
    id = "pi_test_fake_" <> unique()

    intent = %{
      "id" => id,
      "object" => "payment_intent",
      "amount" => String.to_integer(form["amount"] || "0"),
      "currency" => form["currency"],
      "customer" => form["customer"],
      "payment_method" => form["payment_method"],
      "metadata" => form["metadata"] || %{},
      "status" => "succeeded",
      "created" => System.unique_integer([:monotonic])
    }

    answer =
      cond do
        lookup({:card, form["customer"], form["payment_method"]}) == nil ->
          {400, %{"error" => %{"type" => "invalid_request_error", "code" => "resource_missing"}}}

        code = take(:decline) ->
          status =
            if code == "authentication_required",
              do: "requires_action",
              else: "requires_payment_method"

          intent = %{intent | "status" => status}
          :ets.insert(table(), {{:intent, id}, intent})

          {402,
           %{
             "error" => %{
               "type" => "card_error",
               "code" => code,
               "decline_code" => code,
               "payment_intent" => intent
             }
           }}

        true ->
          :ets.insert(table(), {{:intent, id}, intent})
          {200, intent}
      end

    if key, do: :ets.insert(table(), {{:intent_key, key}, answer})
    answer
  end

  defp take(key) do
    case :ets.take(table(), key) do
      [{^key, value}] -> value
      [] -> nil
    end
  end

  @doc """
  Makes the next `POST /v1/refunds` answer `status`. A 409, a concurrent
  request under the same key, still makes the refund; any other status
  makes none.
  """
  @spec answer_next_refund(400..599) :: :ok
  def answer_next_refund(status) when status in 400..599 do
    :ets.insert(table(), {:refund_answer, status})
    :ok
  end

  defp refund(form, key) do
    case key && lookup({:refund_key, key}) do
      id when is_binary(id) -> lookup({:refund, id})
      _new -> create_refund(form, key)
    end
  end

  @doc "Every refund made, oldest first."
  @spec refunds() :: [map()]
  def refunds do
    table()
    |> :ets.match({{:refund, :_}, :"$1"})
    |> List.flatten()
    |> Enum.sort_by(& &1["created"])
  end

  @doc "Every session created, oldest first."
  @spec sessions() :: [map()]
  def sessions do
    table()
    |> :ets.match({{:session, :_}, :"$1"})
    |> List.flatten()
    |> Enum.sort_by(& &1["created"])
  end

  @doc "The session `id`, or `nil`."
  @spec session(String.t()) :: map() | nil
  def session(id), do: lookup({:session, id})

  @doc "Marks session `id` paid, as Stripe does once the shopper pays."
  @spec pay(String.t()) :: map()
  def pay(id) do
    suffix = String.replace_prefix(id, "cs_test_fake_", "")
    intent = "pi_test_fake_" <> suffix

    session =
      Map.merge(session(id), %{
        "payment_status" => "paid",
        "status" => "complete",
        "payment_intent" => intent
      })

    session =
      if session["customer_creation"] == "always" do
        customer = "cus_test_fake_" <> suffix
        card = "pm_test_fake_" <> suffix

        :ets.insert(table(), [
          {{:card, customer, card}, true},
          {{:intent, intent},
           %{
             "id" => intent,
             "object" => "payment_intent",
             "amount" => session["amount_total"],
             "currency" => session["currency"],
             "customer" => customer,
             "payment_method" => card,
             "setup_future_usage" => "off_session",
             "status" => "succeeded",
             "created" => System.unique_integer([:monotonic])
           }}
        ])

        Map.put(session, "customer", customer)
      else
        session
      end

    :ets.insert(table(), {{:session, id}, session})
    session
  end

  @doc "Completes session `id` with its payment still processing, as a bank debit leaves it."
  @spec process(String.t()) :: map()
  def process(id) do
    session =
      Map.merge(session(id), %{
        "status" => "complete",
        "payment_intent" => "pi_test_fake_" <> String.replace_prefix(id, "cs_test_fake_", "")
      })

    :ets.insert(table(), {{:session, id}, session})
    session
  end

  @doc "Pays processing session `id` and delivers `checkout.session.async_payment_succeeded`."
  @spec settle(String.t()) :: map()
  def settle(id) do
    session = pay(id)
    deliver(id, "checkout.session.async_payment_succeeded")
    session
  end

  @doc """
  Posts the signed `type` event for session `id` to the `deliver_to/1`
  address, when set, from a process of its own: the caller does not wait
  for the application to answer.
  """
  @spec deliver(String.t(), String.t()) :: :ok
  def deliver(id, type) do
    with url when is_binary(url) <- lookup(:webhook_url) do
      {body, signature} = event(id, type: type)

      Task.start(fn ->
        LagrangePayments.Http.request(:fake, [],
          method: :post,
          url: url,
          body: body,
          headers: [{"content-type", "application/json"}, {"stripe-signature", signature}]
        )
      end)
    end

    :ok
  end

  @doc """
  The webhook request Stripe would send for session `id`: `{body,
  signature}`, signed with `secret` (the configured `:webhook_secret` by
  default) at `opts[:at]`, a Unix time.
  """
  @spec event(String.t(), keyword()) :: {binary(), String.t()}
  def event(id, opts \\ []) do
    type = Keyword.get(opts, :type, "checkout.session.completed")

    secret =
      Keyword.get_lazy(opts, :secret, fn ->
        Application.get_env(:lagrange_payments, :webhook_secret)
      end)

    at = Keyword.get_lazy(opts, :at, fn -> System.system_time(:second) end)

    body =
      Jason.encode!(%{
        "id" => "evt_fake_" <> unique(),
        "object" => "event",
        "type" => type,
        "livemode" => false,
        "data" => %{"object" => session(id) || %{"id" => id}}
      })

    {body, LagrangePayments.Webhook.sign(body, secret, at)}
  end

  @doc "Points new sessions' `url` at `base`, where `LagrangePayments.Fake.Checkout` is served."
  @spec checkout_at(String.t()) :: :ok
  def checkout_at(base) when is_binary(base) do
    :ets.insert(table(), {:checkout_url, base})
    :ok
  end

  @doc "Names the address `deliver/2` posts webhook events to."
  @spec deliver_to(String.t()) :: :ok
  def deliver_to(url) when is_binary(url) do
    :ets.insert(table(), {:webhook_url, url})
    :ok
  end

  @doc "Forgets every session and both addresses."
  @spec reset() :: :ok
  def reset do
    :ets.delete_all_objects(table())
    :ok
  end

  defp create(form, key) do
    id = "cs_test_fake_" <> unique()

    lines = form |> Map.get("line_items", %{}) |> Map.values()

    total =
      lines
      |> Enum.map(fn line ->
        String.to_integer(line["quantity"]) *
          String.to_integer(get_in(line, ["price_data", "unit_amount"]))
      end)
      |> Enum.sum()

    session = %{
      "id" => id,
      "object" => "checkout.session",
      "url" => checkout_url() <> "/c/pay/" <> id,
      "client_reference_id" => form["client_reference_id"],
      "success_url" => String.replace(form["success_url"] || "", "{CHECKOUT_SESSION_ID}", id),
      "cancel_url" => form["cancel_url"],
      "mode" => form["mode"],
      "customer_creation" => form["customer_creation"],
      "currency" => lines |> List.first(%{}) |> get_in(["price_data", "currency"]),
      "amount_total" => total,
      "payment_status" => "unpaid",
      "status" => "open",
      "livemode" => false,
      "created" => System.unique_integer([:monotonic])
    }

    :ets.insert(table(), {{:session, id}, session})
    if key, do: :ets.insert(table(), {{:key, key}, id})
    session
  end

  defp create_refund(form, key) do
    id = "re_test_fake_" <> unique()

    refund = %{
      "id" => id,
      "object" => "refund",
      "payment_intent" => form["payment_intent"],
      "amount" => String.to_integer(form["amount"] || "0"),
      "status" => "succeeded",
      "created" => System.unique_integer([:monotonic])
    }

    :ets.insert(table(), {{:refund, id}, refund})
    if key, do: :ets.insert(table(), {{:refund_key, key}, id})
    refund
  end

  defp checkout_url, do: lookup(:checkout_url) || "https://checkout.stripe.com"

  defp lookup(key) do
    case :ets.lookup(table(), key) do
      [{^key, value}] -> value
      [] -> nil
    end
  end

  defp json(conn, status, body) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(body))
  end

  defp unique, do: Base.encode16(:crypto.strong_rand_bytes(8), case: :lower)

  defp table do
    if :ets.whereis(@table) == :undefined do
      parent = self()

      spawn(fn ->
        try do
          :ets.new(@table, [:named_table, :public, :set])
        rescue
          ArgumentError -> :already_there
        end

        send(parent, {@table, :ready})
        Process.sleep(:infinity)
      end)

      receive do
        {@table, :ready} -> :ok
      after
        1_000 -> :ok
      end
    end

    @table
  end
end
