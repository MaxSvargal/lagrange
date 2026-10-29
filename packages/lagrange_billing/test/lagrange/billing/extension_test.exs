defmodule Lagrange.Billing.ExtensionTest do
  # Sync: node_global, app_env -- the product is app env and `Declaration.load!/0` writes a persistent term.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Billing.Plan
  alias Lagrange.Product.Declaration

  defmodule Other do
    @moduledoc false
    @behaviour Lagrange.Extension
  end

  defmodule Unbilled do
    use Lagrange.Product

    identity do
      name("Unbilled")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Billing.ExtensionTest.Other)
    end
  end

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{product: Unbilled})
    on_exit(fn -> Declaration.load!() end)
  end

  @tag scenario: "platform/FR-077/S2"
  test "seeding plans for a product without billing is refused and writes no plan" do
    assert {:error, {:extension_not_registered, Lagrange.Billing.Extension}} =
             Lagrange.Billing.seed_plans()

    assert Ash.read!(Plan, authorize?: false) == []
  end

  @tag scenario: "platform/FR-077/S3"
  test "a Stripe delivery to a product without billing finds no route and stores nothing" do
    assert {:error, :not_found} =
             Lagrange.Webhooks.Inbound.receive("stripe", ~s({"id":"evt_unbilled"}), [])

    assert Ash.read!(Lagrange.Webhooks.InboundReceipt, authorize?: false) == []
  end
end
