defmodule Lagrange.Promoted.BillTenantsForPlansAndTokens.Billing.AdminBillingTest do
  @moduledoc """
  `admin-console/FR-005/S2` -- filtering subscriptions by past due lists
  exactly the past-due ones, and no screen edits a mirrored field.

  The operator is made and signed in with the admin app's own fixtures
  (`LagrangeAdminWeb.OperatorFixtures`), as a deployment makes one.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:operator]
  @moduletag signed_in: :operator
  setup do
    with_config(:lagrange_billing, [
      {Lagrange.Billing.Payments, provider: PaymentProviders.Providers.Fake}
    ])

    :ok
  end

  defp plan! do
    Lagrange.Billing.seed_plan!(
      %{key: "team", tier: :pro, prices: %{"USD" => 2500}, included_tokens: 1_000},
      authorize?: false
    )
  end

  defp subscribe!(tenant, plan) do
    now = DateTime.utc_now()

    Ash.Seed.seed!(Lagrange.Billing.Subscription, %{
      tenant_id: tenant.id,
      plan_id: plan.id,
      provider: "contract",
      status: :active,
      currency: "USD",
      current_period_start: DateTime.add(now, -1, :day),
      current_period_end: DateTime.add(now, 29, :day)
    })

    derive!(tenant)
  end

  defp set_status!(tenant, status) do
    Ash.Seed.update!(subscription!(tenant), %{status: status})
    derive!(tenant)
  end

  defp derive!(tenant) do
    Lagrange.Tenancy.Tenant
    |> Ash.get!(tenant.id, authorize?: false)
    |> Lagrange.Tenancy.derive_tenant_plan!(authorize?: false)

    subscription!(tenant)
  end

  defp subscription!(tenant) do
    Lagrange.Billing.Subscription
    |> Ash.Query.set_tenant(tenant.id)
    |> Ash.read_one!(authorize?: false)
  end

  defp rows(html) do
    [body] = Regex.run(~r{<tbody.*?</tbody>}s, html)
    body
  end

  defp path(base, filters), do: base <> "?" <> Plug.Conn.Query.encode(%{filters: filters})

  describe "admin-console/FR-005/S2" do
    @tag subject: "LagrangeAdminWeb.SubscriptionLive/the-past-due-filter-lists-exactly-the"
    test "the past-due filter lists exactly the past-due subscriptions", ctx do
      plan = plan!()

      [active, past_due, canceled] =
        for status <- [:active, :past_due, :canceled] do
          tenant = Generators.Tenancy.active_tenant()
          subscribe!(tenant, plan)
          if status != :active, do: set_status!(tenant, status)
          tenant
        end

      {:ok, _view, html} =
        live(ctx.conn, path("/billing/subscriptions", %{status: "past_due"}))

      rows = rows(html)
      assert rows =~ past_due.name
      refute rows =~ active.name
      refute rows =~ canceled.name
    end

    @tag subject: "LagrangeAdminWeb.SubscriptionLive/no-subscription-field-is-editable-from-the"
    @tag given: [:tenant, :operator]
    test "no subscription field is editable from the admin", %{tenant: tenant} = ctx do
      subscription = subscribe!(tenant, plan!())

      {:ok, _view, html} = live(ctx.conn, "/billing/subscriptions/#{subscription.id}/show")
      refute html =~ ~r/<(input|select|textarea)[^>]*name="[^"]*status/

      assert {:error, _} =
               (try do
                  live(ctx.conn, "/billing/subscriptions/#{subscription.id}/edit")
                rescue
                  error -> {:error, error}
                end)
    end
  end
end
