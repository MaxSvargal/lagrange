# guards: design/FR-335, one capped request with a named failure kind for every provider
defmodule LagrangePayments.HttpTest do
  use ExUnit.Case, async: true

  @moduletag :capture_log

  alias LagrangePayments.Http

  @base [base_url: "http://localhost", plug: {Req.Test, __MODULE__}]

  test "a 2xx JSON object is the body" do
    Req.Test.stub(__MODULE__, &Req.Test.json(&1, %{"id" => "cs_1"}))

    assert Http.request(:stripe, @base, method: :get, url: "/v1/x") == {:ok, %{"id" => "cs_1"}}
  end

  test "a refusal keeps its provider, status and body, and names its kind" do
    Req.Test.stub(__MODULE__, fn conn ->
      conn
      |> Plug.Conn.put_status(402)
      |> Req.Test.json(%{"error" => %{"code" => "card_declined"}})
    end)

    assert {:error, {:stripe, 402, %{"error" => %{"code" => "card_declined"}}} = error} =
             Http.request(:stripe, @base, method: :post, url: "/v1/x")

    assert Http.kind(error) == :refused
  end

  test "an answer longer than the cap is not read" do
    Req.Test.stub(__MODULE__, &Plug.Conn.send_resp(&1, 200, String.duplicate("a", 64)))

    assert {:error, {:yookassa, 200, :too_large} = error} =
             Http.request(:yookassa, @base, [method: :get, url: "/v3/x"], cap: 16)

    assert Http.kind(error) == :too_large
  end

  test "the call's headers join the provider's" do
    Req.Test.stub(__MODULE__, fn conn ->
      Req.Test.json(conn, %{
        "version" => Plug.Conn.get_req_header(conn, "stripe-version"),
        "key" => Plug.Conn.get_req_header(conn, "idempotency-key")
      })
    end)

    base = [headers: [{"stripe-version", "v"}]] ++ @base

    assert {:ok, %{"version" => ["v"], "key" => ["k"]}} =
             Http.request(:stripe, base,
               method: :post,
               url: "/v1/x",
               headers: [{"idempotency-key", "k"}]
             )
  end

  test "each failure has a kind" do
    assert Http.kind({:stripe, 401, %{}}) == :unauthorized
    assert Http.kind({:stripe, 503, ""}) == :unreachable
    assert Http.kind(%Req.TransportError{reason: :econnrefused}) == :unreachable
  end

  test "every Stripe request starts from the one pinned version, the key and no retry" do
    options = LagrangePayments.Stripe.request_options("sk_test_1")

    assert {"stripe-version", LagrangePayments.Stripe.version()} in options[:headers]
    assert LagrangePayments.Stripe.version() == "2025-08-27.basil"
    assert options[:auth] == {:bearer, "sk_test_1"}
    assert options[:retry] == false
  end
end
