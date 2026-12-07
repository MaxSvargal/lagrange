defmodule Lagrange.Integrations.CallbackTest do
  @moduledoc """
  `platform/FR-364/S1` and `S2`: a provider's callback is routed by the
  connection id in its path, verified and fetched again through that
  connection, and never read for another organization's connection.
  """
  # protects: a callback's claimed status never pays an order; another organization's connection is unknown
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Integrations
  alias Lagrange.Integrations.Callback
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    [o, p] =
      for _ <- 1..2 do
        tenant = Generators.Tenancy.active_tenant()
        {owner, _password} = Generators.Accounts.user()
        Generators.Accounts.membership(owner, tenant)
        %{tenant: tenant, scope: scope_for(tenant, owner)}
      end

    stripe()
    %{o: o, p: p}
  end

  # Stripe's API: session `cs_p1` is open and unpaid, any other is unknown;
  # each call is told to the test with its path and bearer.
  defp stripe do
    test = self()
    with_config(:lagrange_payments, req_options: [plug: {Req.Test, __MODULE__}])

    Req.Test.stub(__MODULE__, fn conn ->
      [auth] = Plug.Conn.get_req_header(conn, "authorization")
      send(test, {:stripe, conn.request_path, auth})

      case conn.request_path do
        "/v1/checkout/sessions/cs_p1" ->
          Req.Test.json(conn, %{
            "id" => "cs_p1",
            "status" => "open",
            "payment_status" => "unpaid",
            "amount_total" => 1000,
            "currency" => "usd",
            "client_reference_id" => "order-1"
          })

        _unknown ->
          conn
          |> Plug.Conn.put_status(404)
          |> Req.Test.json(%{"error" => %{"code" => "resource_missing"}})
      end
    end)
  end

  defp connect(org, key) do
    %{
      provider: :stripe,
      name: "Stripe",
      credentials: %{secret_key: key, webhook_secret: "whsec_" <> key}
    }
    |> Integrations.create_connection!(scope: org.scope)
    |> Integrations.activate!(scope: org.scope)
  end

  defp orders do
    test = self()
    order = %{id: "order-1", state: :pending, total_cents: 1000, currency: "USD"}

    %{
      find: fn _provider, "cs_p1" -> {:ok, order} end,
      get: fn _id -> {:ok, order} end,
      mark_paid: fn order, payment -> send(test, {:marked_paid, order.id, payment}) end
    }
  end

  defp paid_callback(secret) do
    body =
      Jason.encode!(%{
        "type" => "checkout.session.completed",
        "data" => %{
          "object" => %{"id" => "cs_p1", "payment_status" => "paid", "status" => "complete"}
        }
      })

    Plug.Test.conn(:post, "/", body)
    |> Plug.Conn.put_req_header("stripe-signature", LagrangePayments.Webhook.sign(body, secret))
    |> Plug.Conn.assign(:raw_body, body)
  end

  defp flush do
    receive do
      {:stripe, _path, _auth} -> flush()
    after
      0 -> :ok
    end
  end

  @tag scenario: "platform/FR-364/S1"
  test "a forged paid callback changes nothing", %{o: o} do
    connection = connect(o, "sk_test_o")
    flush()

    assert {200, :unpaid} =
             Callback.handle(
               o.tenant.id,
               :payments,
               connection.id,
               paid_callback("whsec_sk_test_o"),
               orders()
             )

    assert_received {:stripe, "/v1/checkout/sessions/cs_p1", "Bearer sk_test_o"}
    refute_received {:marked_paid, _order, _payment}

    assert {:ok, %{results: entries}} =
             Integrations.exchanges_for_connection(o.tenant.id, connection.id, scope: o.scope)

    assert [entry] = Enum.filter(entries, &(&1.operation == :callback))
    refute inspect(entry) =~ "sk_test_o"
  end

  @tag scenario: "platform/FR-364/S2"
  test "a callback names another organization's connection", %{o: o, p: p} do
    connect(o, "sk_test_o")
    theirs = connect(p, "sk_test_p")
    flush()

    assert {404, {:error, :no_connection}} =
             Callback.handle(
               o.tenant.id,
               :payments,
               theirs.id,
               paid_callback("whsec_sk_test_p"),
               orders()
             )

    refute_received {:stripe, _path, _auth}
    refute_received {:marked_paid, _order, _payment}

    assert {:ok, %{results: entries}} =
             Integrations.exchanges_for_connection(p.tenant.id, theirs.id, scope: p.scope)

    refute Enum.any?(entries, &(&1.operation == :callback))
  end

  @tag subject: "Lagrange.Integrations.Callback/routes-by-connection-id"
  test "the plug routes a callback by the connection id in its path", %{o: o} do
    connection = connect(o, "sk_test_o")
    flush()
    opts = Callback.init(handlers: [payments: fn _tenant_id -> orders() end])

    conn =
      paid_callback("whsec_sk_test_o")
      |> Map.merge(%{path_info: ["_integrations", "payments", connection.id]})
      |> Plug.Conn.assign(:tenant_id, o.tenant.id)
      |> Callback.call(opts)

    assert conn.halted
    assert conn.status == 200
    refute_received {:marked_paid, _order, _payment}
  end
end
