defmodule Lagrange.Hosting.StripeRequestTest do
  @moduledoc """
  `billing/FR-002`, `sandbox/FR-244`: the platform's billing and a person's
  connected account reach Stripe through one request with one pinned API
  version, against `Req.Test` stubs.
  """
  # rewrites application env other tests read
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  alias Lagrange.Billing.Providers.Stripe.Request
  alias Lagrange.Hosting.StripeConnect

  @root Path.expand("../../../../..", __DIR__)

  setup do
    previous_connect = Lagrange.Config.get_env(:lagrange_hosting, StripeConnect, [])
    test = self()

    with_config(:lagrange_hosting, [
      {StripeConnect, Keyword.put(previous_connect, :req_options, plug: {Req.Test, __MODULE__})}
    ])

    Req.Test.stub(__MODULE__, fn conn ->
      send(test, {:stripe, conn.request_path, conn.req_headers})

      case conn.request_path do
        "/v1/account" ->
          Req.Test.json(conn, %{"id" => "acct_1"})

        "/v1/customers" ->
          Req.Test.json(conn, %{"id" => "cus_1"})

        _other ->
          conn |> Plug.Conn.put_status(404) |> Req.Test.json(%{"error" => %{"message" => "gone"}})
      end
    end)

    :ok
  end

  describe "billing/FR-002 and sandbox/FR-244" do
    @tag subject: "Lagrange.Hosting.StripeConnect/billing-connected-account-send-same"
    test "billing and a connected account send the same Stripe-Version" do
      assert {:ok, %{"id" => "cus_1"}} =
               Request.request(:post, "/v1/customers", "sk_test_billing",
                 form: [name: "Acme"],
                 req_options: [plug: {Req.Test, __MODULE__}]
               )

      assert_receive {:stripe, "/v1/customers", billing}

      assert {:ok, %{id: "acct_1"}} = StripeConnect.account("sk_test_person")
      assert_receive {:stripe, "/v1/account", connect}

      assert version(billing) == Request.version()
      assert version(connect) == Request.version()
    end

    @tag subject: "Lagrange.Hosting.StripeConnect/both-answer-refusal-one-shape"
    test "both answer a refusal in one shape" do
      assert {:error, {:stripe, 404, "gone"}} =
               Request.request(:delete, "/v1/subscriptions/sub_1", "sk_test_billing",
                 req_options: [plug: {Req.Test, __MODULE__}]
               )

      assert :ok = StripeConnect.delete_endpoint("sk_test_person", "we_1")
    end

    @tag subject: "Lagrange.Hosting.StripeConnect/one-module-platform-pins-api"
    test "one module in the platform and its SDK pins the API version" do
      pins =
        "packages/*/lib/**/*.ex"
        |> then(&Path.wildcard(Path.join(@root, &1)))
        |> Enum.filter(&(File.read!(&1) =~ ~r/"stripe-version"/i))

      assert pins == [
               Path.join(@root, "packages/payment_providers/lib/payment_providers/stripe.ex")
             ]

      assert Request.version() == PaymentProviders.Stripe.version()
    end
  end

  defp version(headers), do: headers |> List.keyfind("stripe-version", 0) |> elem(1)
end
