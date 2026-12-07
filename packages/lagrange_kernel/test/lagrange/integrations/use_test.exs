defmodule Lagrange.Integrations.UseTest do
  @moduledoc """
  `platform/FR-362/S1` and `S2`: a `:payments` connection is used by call
  with its own organization's credentials, logged masked, and an unchecked
  one is not used.
  """
  # protects: use by call through the organization's own connection, never another's
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.Integrations
  alias Lagrange.Integrations.Context
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    [o, p] =
      for _ <- 1..2 do
        tenant = Generators.Tenancy.active_tenant()
        {owner, _password} = Generators.Accounts.user()
        Generators.Accounts.membership(owner, tenant)
        %{tenant: tenant, scope: scope_for(tenant, owner)}
      end

    %{o: o, p: p}
  end

  # The fake provider's service: a call with the key "sk-bad" is refused, every
  # other call answers 200 and is told to the test with its form.
  defp service do
    test = self()

    Req.Test.stub(Integrations, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      form = URI.decode_query(body)
      send(test, {:called, List.last(conn.path_info), form})

      if form["password"] == "sk-bad",
        do: conn |> Plug.Conn.put_status(401) |> Req.Test.json(%{"error" => "invalid key"}),
        else: Req.Test.json(conn, %{"id" => "pay-1"})
    end)
  end

  defp connect(org, key) do
    %{provider: :fake_payments, name: "Payments", credentials: %{password: key}}
    |> Integrations.create_connection!(scope: org.scope)
    |> Integrations.activate!(scope: org.scope)
    |> Integrations.make_default!(scope: org.scope)
  end

  defp start_payment(adapter, ctx) do
    with {:ok, %{body: body}} <-
           Context.request(ctx, :start,
             method: :post,
             url: "#{ctx.settings[:url]}/start",
             form: %{password: ctx.secrets[:password], amount: "1000"}
           ) do
      {:ok, {adapter, body["id"]}}
    end
  end

  @tag scenario: "platform/FR-362/S1"
  test "a payment starts with the organization's own keys", %{o: o, p: p} do
    service()
    connection = connect(o, "sk-o")
    connect(p, "sk-p")
    flush()

    assert {:ok, {Lagrange.Integrations.Providers.Stub, "pay-1"}} =
             Integrations.use(o.tenant.id, :payments, &start_payment/2)

    assert_received {:called, "start", %{"password" => "sk-o"}}
    refute_received {:called, _operation, %{"password" => "sk-p"}}

    assert {:ok, %{results: entries}} =
             Integrations.exchanges_for_connection(o.tenant.id, connection.id, scope: o.scope)

    assert [entry] = Enum.filter(entries, &(&1.operation == :start))
    refute inspect(entry) =~ "sk-o"

    stripe_service()
    stripe = connect_stripe(o, "sk_test_o")
    connect_stripe(p, "sk_test_p")
    flush_stripe()

    assert {:ok, %{ref: "cs_1"}} =
             Integrations.use(
               o.tenant.id,
               :payments,
               &stripe_start/2,
               connection: stripe.id
             )

    assert_received {:stripe, "POST", "Bearer sk_test_o"}
    refute_received {:stripe, _method, "Bearer sk_test_p"}

    assert {:ok, %{results: entries}} =
             Integrations.exchanges_for_connection(o.tenant.id, stripe.id, scope: o.scope)

    assert [entry] = Enum.filter(entries, &(&1.operation == :start))
    refute inspect(entry) =~ "sk_test_o"
  end

  # Stripe's API: an unknown Checkout Session is 404, a new one is `cs_1`;
  # each call is told to the test with its bearer.
  defp stripe_service do
    test = self()

    Req.Test.stub(Integrations, fn conn ->
      [auth] = Plug.Conn.get_req_header(conn, "authorization")
      send(test, {:stripe, conn.method, auth})

      case conn.method do
        "GET" ->
          conn
          |> Plug.Conn.put_status(404)
          |> Req.Test.json(%{"error" => %{"code" => "resource_missing"}})

        "POST" ->
          Req.Test.json(conn, %{"id" => "cs_1", "url" => "https://checkout.stripe.test/cs_1"})
      end
    end)
  end

  defp connect_stripe(org, key) do
    %{provider: :stripe, name: "Stripe", credentials: %{secret_key: key, webhook_secret: "whsec"}}
    |> Integrations.create_connection!(scope: org.scope)
    |> Integrations.activate!(scope: org.scope)
  end

  defp stripe_start(adapter, ctx) do
    order = %{
      id: "order-1",
      currency: "USD",
      total_cents: 1000,
      lines: [%{name: "Tea", unit_cents: 1000, quantity: 1}]
    }

    adapter.call(ctx, :start, [order, "https://shop.test/done", "order-order-1-1"])
  end

  @tag subject: "Lagrange.Integrations.Inputs.credentials/2/missing-credential"
  test "a payments connection missing a credential is refused", %{o: o} do
    assert {:error, error} =
             Integrations.create_connection(
               %{provider: :stripe, name: "Stripe", credentials: %{secret_key: "sk_test_o"}},
               scope: o.scope
             )

    assert Exception.message(error) =~ ~s(missing credential "webhook_secret")
  end

  @tag scenario: "platform/FR-362/S2"
  test "an unchecked payments connection is not used", %{o: o} do
    service()

    connection =
      Integrations.create_connection!(
        %{provider: :fake_payments, name: "Payments", credentials: %{password: "sk-bad"}},
        scope: o.scope
      )

    assert {:error, error} = Integrations.activate(connection, scope: o.scope)
    assert Exception.message(error) =~ "invalid key"

    assert Ash.get!(Lagrange.Integrations.Connection, connection.id,
             tenant: o.tenant.id,
             authorize?: false
           ).state == :draft

    flush()
    assert {:error, :no_connection} = Integrations.use(o.tenant.id, :payments, &start_payment/2)
    refute_received {:called, "start", _form}
  end

  defp flush_stripe do
    receive do
      {:stripe, _method, _auth} -> flush_stripe()
    after
      0 -> :ok
    end
  end

  defp flush do
    receive do
      {:called, _operation, _form} -> flush()
    after
      0 -> :ok
    end
  end
end
