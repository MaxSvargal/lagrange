defmodule AxonnPayments.Fake do
  @moduledoc """
  Stripe for an application's tests, as a plug `Req` sends requests to:
  `config :axonn_payments, req_options: [plug: AxonnPayments.Fake]`.

  It answers `POST /v1/checkout/sessions` (one session per idempotency key)
  and `GET /v1/checkout/sessions/:id`. A session is `"unpaid"` until
  `pay/1`; `event/2` is the signed webhook request Stripe would then send.
  `POST /v1/refunds` refunds a paid session's payment intent once per
  idempotency key, `"succeeded"` at once, and `GET /v1/refunds/:id` reads
  it; `refunds/0` lists them.
  Sessions are shared by every process of the test run; `reset/0` forgets
  them.
  """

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

    refund =
      case key && lookup({:refund_key, key}) do
        id when is_binary(id) -> lookup({:refund, id})
        _new -> create_refund(form, key)
      end

    json(conn, 200, refund)
  end

  def call(%Plug.Conn{method: "GET", path_info: ["v1", "refunds", id]} = conn, _opts) do
    case lookup({:refund, id}) do
      nil -> json(conn, 404, %{"error" => %{"type" => "invalid_request_error"}})
      refund -> json(conn, 200, refund)
    end
  end

  def call(conn, _opts), do: json(conn, 404, %{"error" => %{"type" => "invalid_request_error"}})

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
    session =
      Map.merge(session(id), %{
        "payment_status" => "paid",
        "status" => "complete",
        "payment_intent" => "pi_test_fake_" <> String.replace_prefix(id, "cs_test_fake_", "")
      })

    :ets.insert(table(), {{:session, id}, session})
    session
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
        Application.get_env(:axonn_payments, :webhook_secret)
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

    {body, AxonnPayments.Webhook.sign(body, secret, at)}
  end

  @doc "Forgets every session."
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
      "url" => "https://checkout.stripe.com/c/pay/" <> id,
      "client_reference_id" => form["client_reference_id"],
      "success_url" => String.replace(form["success_url"] || "", "{CHECKOUT_SESSION_ID}", id),
      "cancel_url" => form["cancel_url"],
      "mode" => form["mode"],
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
