# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-bill-tenants-for-plans-and-tokens/contract/provider_boundary_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

Code.require_file("support/billing.exs", __DIR__)

defmodule Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.ProviderBoundaryTest do
  @moduledoc """
  `billing/FR-001/S1` -- a second provider needs no domain change. The fake
  provider stands in for Stripe, and checkout, webhook processing, the
  mirror and usage reporting all run against it. No billing resource names a
  provider-specific concept.
  `billing/FR-007/S1` -- with no provider configured, billing is off: nothing
  is reported, every tenant keeps its plan, and a credential never appears in
  an inspected value.
  """
  # Sync: binds the node-global billing provider config.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  @resources [
    Axonn.Billing.Plan,
    Axonn.Billing.BillingAccount,
    Axonn.Billing.Subscription,
    Axonn.Billing.ProviderEvent,
    Axonn.Billing.UsageReport
  ]

  describe "billing/FR-001/S1" do
    @tag subject: "Axonn.Billing/checkout-webhook-mirror-and-usage"
    @tag given: [:tenant]
    test "checkout, webhook, mirror and usage run against the fake provider", %{tenant: tenant} do
      Support.use_provider(Fake)
      assert Axonn.Billing.enabled?()
      assert Axonn.Billing.provider() == Fake

      plan = Support.plan!()

      assert {:ok, url} =
               Axonn.Billing.checkout_url(
                 tenant,
                 plan,
                 "https://studio.test/back",
                 "https://studio.test/back",
                 authorize?: false
               )

      assert url =~ plan.provider_refs["fake"]["price"]

      subscription = Support.subscribe!(tenant, plan)
      assert subscription.status == :active
      assert subscription.plan_id == plan.id
      assert Support.tenant!(tenant).plan == :pro

      Support.consume!(tenant, Support.included_tokens() + 250)
      assert :ok = Axonn.Billing.report_usage()

      assert [{:report_usage, [customer_ref, 250, _key]}] = Fake.calls(:report_usage)
      assert customer_ref == Support.account!(tenant).customer_ref
    end

    @tag subject: "Axonn.Billing/no-billing-resource-names-provider"
    test "no billing resource names a provider in an attribute or an action" do
      for resource <- @resources do
        names =
          Enum.map(Ash.Resource.Info.attributes(resource), & &1.name) ++
            Enum.map(Ash.Resource.Info.actions(resource), & &1.name)

        for name <- names do
          refute to_string(name) =~ ~r/stripe/i, "#{inspect(resource)}.#{name} names a provider"
        end
      end
    end
  end

  describe "billing/FR-007/S1" do
    @tag subject: "Axonn.Billing/no-provider-billing-is-off"
    @tag given: [:tenant]
    test "no provider: billing is off, nothing is reported, and plans stay", %{tenant: tenant} do
      Support.use_provider(nil)
      refute Axonn.Billing.enabled?()
      assert Axonn.Billing.provider() == nil

      admin = Generators.Accounts.platform_admin()
      Axonn.Tenancy.set_tenant_plan!(tenant, :pro, actor: admin)
      Support.consume!(tenant, 50_000)

      assert :ok = Axonn.Billing.report_usage()
      assert Ash.count!(Axonn.Billing.UsageReport, authorize?: false) == 0

      assert {:ok, tenant} =
               Axonn.Tenancy.derive_tenant_plan(Support.tenant!(tenant), actor: admin)

      assert tenant.plan == :pro
    end

    @tag subject: "Axonn.Billing.Secret/credential-is-redacted-wherever-it"
    test "a credential is redacted wherever it is inspected" do
      raw = "sk_test_contract_#{System.unique_integer([:positive])}"
      secret = Axonn.Billing.Secret.new(raw)

      assert Axonn.Billing.Secret.reveal(secret) == raw
      refute inspect(secret) =~ raw
      refute inspect(%{config: [secret_key: secret]}) =~ raw
      refute Exception.message(%RuntimeError{message: inspect(secret)}) =~ raw
    end
  end
end
