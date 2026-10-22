Code.require_file(
  "../bill_tenants_for_plans_and_tokens/support/billing.exs",
  __DIR__
)

defmodule Axonn.Promoted.OneCheckoutPerOrganization.OneCheckoutTest do
  @moduledoc """
  Promoted out of the archived change one-checkout-per-organization.

  `billing/FR-016/S1` -- a subscribed organization is not sent to pay again.
  `billing/FR-016/S2` -- the same plan reuses the open checkout.
  `billing/FR-016/S3` -- another plan replaces the open checkout.
  `billing/FR-016/S4` -- two presses at once open one checkout.

  The Stripe module runs against a stateful in-process plug that holds the
  customer's checkout sessions and records every request.
  """
  # Sync: Sync and real connections: the advisory lock only serialises across connections, and the provider config is node-global.
  use Axonn.Platform.DataCase, async: false
  import AxonnTestKit.Config, only: [with_config: 2]

  @moduletag :real_schemas

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Billing.Providers.Stripe
  alias Axonn.Billing.Secret
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  @success "https://studio.test/settings?section=billing&billing=pending"
  @cancel "https://studio.test/settings?section=billing"

  setup do
    {:ok, world} = Agent.start_link(fn -> %{sessions: [], requests: []} end)

    %{
      world: world,
      team: plan!("team"),
      scale: plan!("scale"),
      tenant: Generators.Tenancy.active_tenant()
    }
  end

  defp plan!(key) do
    Axonn.Billing.seed_plan!(
      %{
        key: key,
        tier: :pro,
        prices: %{"USD" => 2500},
        included_tokens: 1_000,
        provider_refs: %{
          "fake" => %{"price" => "price_#{key}", "meter_price" => "meter_#{key}"},
          "stripe" => %{"price" => "price_#{key}", "meter_price" => "meter_#{key}"}
        }
      },
      authorize?: false
    )
  end

  defp use_stripe(world) do
    plug = fn conn -> serve(world, conn) end

    with_config(:axonn, [
      {Axonn.Billing,
       provider: Stripe,
       secret_key: Secret.new("sk_test_123"),
       webhook_secret: Secret.new("whsec_contract"),
       meter_event_name: "axonn_tokens",
       req_options: [plug: plug]}
    ])
  end

  defp serve(world, conn) do
    {:ok, body, conn} = Plug.Conn.read_body(conn)
    form = URI.decode_query(body)
    path = conn.request_path
    Agent.update(world, &%{&1 | requests: &1.requests ++ [{conn.method, path, form}]})

    reply =
      case {conn.method, path} do
        {"POST", "/v1/customers"} ->
          %{"id" => "cus_1"}

        {"GET", "/v1/checkout/sessions"} ->
          %{"object" => "list", "data" => open_sessions(world)}

        {"POST", "/v1/checkout/sessions"} ->
          receive do
          after
            80 -> :ok
          end

          create_session(world, form)

        {"POST", "/v1/checkout/sessions/" <> rest} ->
          id = String.replace_suffix(rest, "/expire", "")
          expire_session(world, id)
          %{"id" => id, "status" => "expired"}
      end

    Req.Test.json(conn, reply)
  end

  defp create_session(world, form) do
    Agent.get_and_update(world, fn state ->
      n = length(state.sessions) + 1

      session = %{
        "id" => "cs_#{n}",
        "url" => "https://checkout.stripe.test/cs_#{n}",
        "status" => "open",
        "metadata" => %{"price" => form["metadata[price]"]},
        "cancel_url" => form["cancel_url"],
        "success_url" => form["success_url"]
      }

      {session, %{state | sessions: state.sessions ++ [session]}}
    end)
  end

  defp expire_session(world, id) do
    Agent.update(world, fn state ->
      sessions =
        Enum.map(state.sessions, fn
          %{"id" => ^id} = s -> %{s | "status" => "expired"}
          s -> s
        end)

      %{state | sessions: sessions}
    end)
  end

  defp open_sessions(world),
    do: world |> Agent.get(& &1.sessions) |> Enum.filter(&(&1["status"] == "open"))

  defp creates(world),
    do:
      world
      |> Agent.get(& &1.requests)
      |> Enum.filter(&match?({"POST", "/v1/checkout/sessions", _}, &1))

  defp provider_requests(world), do: Agent.get(world, & &1.requests)

  defp press(tenant, plan),
    do: Axonn.Billing.checkout_url(tenant, plan, @success, @cancel, authorize?: false)

  describe "billing/FR-016/S1" do
    for status <- [:active, :past_due, :trialing, :incomplete] do
      @tag subject: "Axonn.Billing/#{status}-subscription-refuses-and-creates-nothing"
      test "a #{status} subscription refuses and creates nothing", ctx do
        %{tenant: t, team: team, world: world} = ctx
        Support.use_provider(Fake)
        assert {:ok, _} = Support.deliver!(t, team, unquote(status))
        use_stripe(world)

        assert {:error, :already_subscribed} = press(t, team)
        assert provider_requests(world) == []
      end
    end

    @tag subject: "Axonn.Billing/canceled-subscription-does-not-refuse"
    test "a canceled subscription does not refuse", ctx do
      %{tenant: t, team: team, world: world} = ctx
      Support.use_provider(Fake)
      assert {:ok, _} = Support.deliver!(t, team, :canceled)
      use_stripe(world)

      assert {:ok, "https://checkout.stripe.test/cs_1"} = press(t, team)
    end
  end

  describe "billing/FR-016/S2" do
    @tag subject: "Axonn.Billing/same-plan-is-given-open"
    test "the same plan is given the open checkout", ctx do
      %{tenant: t, team: team, world: world} = ctx
      use_stripe(world)

      assert {:ok, first} = press(t, team)
      assert {:ok, second} = press(t, team)

      assert first == second
      assert length(creates(world)) == 1
      assert [_one] = open_sessions(world)
    end
  end

  describe "billing/FR-016/S3" do
    @tag subject: "Axonn.Billing/another-plan-ends-earlier-checkout"
    test "another plan ends the earlier checkout and opens a new one", ctx do
      %{tenant: t, team: team, scale: scale, world: world} = ctx
      use_stripe(world)

      assert {:ok, first} = press(t, team)
      assert {:ok, second} = press(t, scale)

      refute first == second

      assert [%{"url" => ^second, "metadata" => %{"price" => "price_scale"}}] =
               open_sessions(world)

      assert length(creates(world)) == 2
    end
  end

  describe "billing/FR-016/S4" do
    @tag subject: "Axonn.Billing/two-presses-at-once-leave"
    test "two presses at once leave one open checkout, and both get it", ctx do
      %{tenant: t, team: team, world: world} = ctx
      use_stripe(world)
      assert {:ok, _account} = Axonn.Billing.ensure_account(t, authorize?: false)

      [a, b] =
        [1, 2]
        |> Enum.map(fn _ -> Task.async(fn -> press(t, team) end) end)
        |> Task.await_many(10_000)

      assert {:ok, url} = a
      assert {:ok, ^url} = b
      assert [_one] = open_sessions(world)
      assert length(creates(world)) == 1
    end
  end
end
