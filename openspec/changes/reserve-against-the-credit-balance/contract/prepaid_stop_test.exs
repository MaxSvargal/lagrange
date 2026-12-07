Code.require_file("support.exs", __DIR__)

defmodule Lagrange.Contract.ReserveCredits.PrepaidStopTest do
  @moduledoc """
  `metering/FR-036`: a plan with no overage price stops at its balance, paid or
  not, and a paid plan with no price-list row is named at boot.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Contract.ReserveCredits.Support
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_billing, [
      {Lagrange.Billing.Payments, provider: LagrangePayments.Providers.Fake}
    ])

    %{tenant: Generators.Tenancy.active_tenant()}
  end

  describe "metering/FR-036/S1 -- a free tenant past its allowance is at its hard limit" do
    @describetag scenario: "metering/FR-036/S1"

    test "30 of 30 used with no grants", %{tenant: tenant} do
      Support.plan!("free", 30)
      Support.consume!(tenant, 30)

      standing = Support.standing!(tenant)
      assert standing.used_credits == 30
      assert standing.included_credits == 30
      assert standing.hard_limit?
    end
  end

  describe "metering/FR-036/S2 -- a paid tenant with an overage price is not stopped" do
    @describetag scenario: "metering/FR-036/S2"

    test "more used than included, with a price", %{tenant: tenant} do
      tenant = Support.subscribe!(tenant, Support.plan!("team", 10, %{"USD" => 5}))
      Support.consume!(tenant, 14)

      standing = Support.standing!(tenant)
      assert standing.used_credits == 14
      assert standing.included_credits == 10
      refute standing.hard_limit?
    end
  end

  describe "metering/FR-036/S4 -- a paid plan with no overage price stops" do
    @describetag scenario: "metering/FR-036/S4"

    test "past its included credits it is at its hard limit and draws nothing", %{tenant: tenant} do
      tenant = Support.subscribe!(tenant, Support.plan!("team", 10))
      Support.consume!(tenant, 10)

      standing = Support.standing!(tenant)
      assert standing.hard_limit?
      assert standing.grant_credits == 0
      assert Lagrange.Billing.CreditPacks.balance(tenant.id) == 0
    end

    test "a tenant with credits under its allowance is not stopped", %{tenant: tenant} do
      tenant = Support.subscribe!(tenant, Support.plan!("team", 10))
      Support.consume!(tenant, 9)

      refute Support.standing!(tenant).hard_limit?
    end
  end

  describe "metering/FR-036/S5 -- a plan that can never stop is named at boot" do
    @describetag scenario: "metering/FR-036/S5"

    test "a paid plan with no row is named and its tenants read zero included", %{tenant: tenant} do
      Support.plan!("pro", 10)
      assert {:warn, message} = Lagrange.Billing.unlisted_paid_plans_check()
      assert message =~ "business"
      assert message =~ "enterprise"
      refute message =~ " pro"

      tenant =
        Ash.Seed.update!(Ash.get!(Lagrange.Tenancy.Tenant, tenant.id, authorize?: false), %{
          plan: :business
        })

      standing = Support.standing!(tenant)
      assert standing.included_credits == 0
      assert standing.hard_limit?
    end
  end
end
