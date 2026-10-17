defmodule Axonn.Billing.StripeRequestTest do
  @moduledoc """
  `billing/FR-002`, `sandbox/FR-244`: the platform's billing and a person's
  connected account reach Stripe through one request with one pinned API
  version, against `Req.Test` stubs.
  """
  # rewrites application env other tests read
  use ExUnit.Case, async: false

  alias Axonn.Billing.Providers.Stripe
  alias Axonn.Billing.Secret
  alias Axonn.Hosting.StripeConnect

  @umbrella Path.expand("../../../../..", __DIR__)

  setup do
    previous_billing = Application.get_env(:axonn, Axonn.Billing)
    previous_connect = Application.get_env(:axonn, StripeConnect, [])
    test = self()

    Application.put_env(:axonn, Axonn.Billing,
      provider: Stripe,
      secret_key: Secret.new("sk_test_billing"),
      req_options: [plug: {Req.Test, __MODULE__}]
    )

    Application.put_env(
      :axonn,
      StripeConnect,
      Keyword.put(previous_connect, :req_options, plug: {Req.Test, __MODULE__})
    )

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

    on_exit(fn ->
      if previous_billing,
        do: Application.put_env(:axonn, Axonn.Billing, previous_billing),
        else: Application.delete_env(:axonn, Axonn.Billing)

      Application.put_env(:axonn, StripeConnect, previous_connect)
    end)

    :ok
  end

  describe "billing/FR-002 and sandbox/FR-244" do
    test "billing and a connected account send the same Stripe-Version" do
      assert {:ok, "cus_1"} = Stripe.create_customer(%{id: "t1", name: "Acme"})
      assert_receive {:stripe, "/v1/customers", billing}

      assert {:ok, %{id: "acct_1"}} = StripeConnect.account("sk_test_person")
      assert_receive {:stripe, "/v1/account", connect}

      assert version(billing) == Stripe.Request.version()
      assert version(connect) == Stripe.Request.version()
    end

    test "both answer a refusal in one shape" do
      assert {:error, {:stripe, 404, "gone"}} = Stripe.cancel("sub_1", "k")
      assert :ok = StripeConnect.delete_endpoint("sk_test_person", "we_1")
    end

    test "one module in the platform pins the API version" do
      pins =
        "{apps,packages}/*/lib/**/*.ex"
        |> then(&Path.wildcard(Path.join(@umbrella, &1)))
        |> Enum.filter(&(File.read!(&1) =~ ~r/"stripe-version"/i))
        |> Enum.map(&Path.relative_to(&1, @umbrella))

      assert pins == ["packages/axonn_platform/lib/axonn/billing/providers/stripe/request.ex"]
    end
  end

  defp version(headers), do: headers |> List.keyfind("stripe-version", 0) |> elem(1)
end
