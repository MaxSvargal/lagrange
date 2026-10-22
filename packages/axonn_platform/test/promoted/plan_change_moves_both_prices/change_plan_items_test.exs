Code.require_file(
  "../bill_tenants_for_plans_and_tokens/support/billing.exs",
  __DIR__
)

defmodule Axonn.Promoted.PlanChangeMovesBothPrices.ChangePlanItemsTest do
  @moduledoc """
  Promoted out of the archived change plan-change-moves-both-prices.

  `billing/FR-014/S1` -- both prices move in one request.
  `billing/FR-014/S2` -- a plan without an overage price drops the overage item.
  `billing/FR-014/S3` -- a plan with an overage price adds it.
  `billing/FR-014/S4` -- a plan with no price at the provider is refused first.

  The real Stripe module runs against a `Req.Test` plug that serves a canned
  subscription and records every request it receives.
  """
  # Sync: binds the node-global billing provider config.
  use Axonn.Platform.DataCase, async: false
  import AxonnTestKit.Config, only: [with_config: 2]

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Billing.Providers.Stripe
  alias Axonn.Billing.Secret
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  @licensed %{
    "id" => "si_plan",
    "price" => %{"id" => "price_old", "recurring" => %{"usage_type" => "licensed"}}
  }
  @metered %{
    "id" => "si_meter",
    "price" => %{"id" => "meter_old", "recurring" => %{"usage_type" => "metered"}}
  }

  @refs %{"price" => "price_new", "meter_price" => "meter_new"}

  defp stripe!(items) do
    with_config(:axonn, [
      {Axonn.Billing,
       provider: Stripe,
       secret_key: Secret.new("sk_test_contract"),
       webhook_secret: Secret.new("whsec_contract"),
       req_options: [plug: {Req.Test, Stripe}]}
    ])

    test_pid = self()

    Req.Test.stub(Stripe, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:stripe, conn.method, conn.request_path, URI.decode_query(body)})

      Req.Test.json(conn, %{
        "object" => "subscription",
        "id" => "sub_x",
        "status" => "active",
        "items" => %{"data" => items}
      })
    end)
  end

  defp posts(acc \\ []) do
    receive do
      {:stripe, "POST", _path, form} -> posts([form | acc])
      {:stripe, _method, _path, _form} -> posts(acc)
    after
      0 -> Enum.reverse(acc)
    end
  end

  setup do
    Support.use_provider(Fake)
    %{tenant: Generators.Tenancy.active_tenant()}
  end

  defp subscribed(tenant), do: Support.subscribe!(tenant, Support.plan!("old"))

  defp stripe_plan!(key, refs) do
    Axonn.Billing.seed_plan!(
      %{
        key: key,
        tier: :pro,
        prices: %{"USD" => 7500},
        included_tokens: 5_000,
        provider_refs: %{"stripe" => refs}
      },
      authorize?: false
    )
  end

  describe "billing/FR-014/S1" do
    @tag subject: "Axonn.Billing/one-request-sets-fixed-item"
    test "one request sets the fixed item and the overage item", %{tenant: t} do
      subscription = subscribed(t)
      stripe!([@metered, @licensed])
      target = stripe_plan!("scale", @refs)

      assert :ok =
               Axonn.Billing.request_plan_change(subscription, target, "contract",
                 authorize?: false
               )

      Axonn.Resource.Effects.Testing.run_effects()
      assert [form] = posts()

      assert form == %{
               "items[0][id]" => "si_plan",
               "items[0][price]" => "price_new",
               "items[1][id]" => "si_meter",
               "items[1][price]" => "meter_new"
             }
    end
  end

  describe "billing/FR-014/S2" do
    @tag subject: "Axonn.Billing.Providers.Stripe/plan-without-overage-price-removes"
    test "a plan without an overage price removes the overage item" do
      stripe!([@licensed, @metered])

      assert :ok = Stripe.change_plan("sub_x", %{"price" => "price_new"}, "key-s2")

      assert [form] = posts()

      assert form == %{
               "items[0][id]" => "si_plan",
               "items[0][price]" => "price_new",
               "items[1][id]" => "si_meter",
               "items[1][deleted]" => "true"
             }
    end
  end

  describe "billing/FR-014/S3" do
    @tag subject: "Axonn.Billing.Providers.Stripe/plan-with-overage-price-adds"
    test "a plan with an overage price adds an item at it" do
      stripe!([@licensed])

      assert :ok = Stripe.change_plan("sub_x", @refs, "key-s3")

      assert [form] = posts()

      assert form == %{
               "items[0][id]" => "si_plan",
               "items[0][price]" => "price_new",
               "items[1][price]" => "meter_new"
             }
    end
  end

  describe "billing/FR-014/S4" do
    @tag subject: "Axonn.Billing/plan-with-no-price-at"
    test "a plan with no price at the provider is refused before any request", %{tenant: t} do
      subscription = subscribed(t)
      stripe!([@licensed, @metered])
      target = stripe_plan!("no_price", %{"meter_price" => "meter_only"})

      assert {:error, error} =
               Axonn.Billing.request_plan_change(subscription, target, "contract",
                 authorize?: false
               )

      assert Exception.message(Ash.Error.to_error_class(error)) =~ "no_price"
      refute_received {:stripe, _, _, _}
    end
  end
end
