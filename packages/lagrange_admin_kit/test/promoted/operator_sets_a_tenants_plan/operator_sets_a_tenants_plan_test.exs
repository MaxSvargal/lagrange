# Promoted from openspec/changes/operator-sets-a-tenants-plan/contract/operator_sets_a_tenants_plan_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.OperatorSetsATenantsPlan.OperatorSetsATenantsPlanTest do
  @moduledoc """
  `admin-console/FR-052/S1` -- an operator sets a tenant's plan from its page,
  with a reason and a fresh code, and the page shows the override beside the
  plan.
  `admin-console/FR-052/S2` -- an operator clears the override from the page
  and the page stops showing it.
  `admin-console/FR-052/S3` -- a row of the list offers setting the plan where
  the tenant is active or suspended, and clearing where an override stands,
  and the house tenant neither; the list's action writes the override.
  `admin-console/FR-052/S4` -- a reason is required, and a plan is required.

  Driven through the admin's own screens with `Phoenix.LiveViewTest`; the
  override's seed is the domain's, as an operator on the command line makes it.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  alias Lagrange.Tenancy.Tenant
  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp tenant(tenant), do: Ash.get!(Tenant, tenant.id, authorize?: false)

  defp overridden(plan, reason) do
    tenant = Generators.Tenancy.active_tenant()

    {:ok, tenant} =
      Lagrange.Tenancy.override_tenant_plan(tenant, plan, reason,
        actor: Generators.Accounts.platform_admin()
      )

    tenant
  end

  defp offers?(view, key, item), do: has_element?(view, "#item-action-#{key}-#{item.id}")

  # Submits the page's open dialog and answers the code prompt with TOTP step
  # `step_up`, or none (`false`) when the operator is already stepped up.
  defp submit(ctx, view, item, step_up) do
    view |> form("#action-form", %{item: item}) |> render_submit()

    if step_up do
      assert has_element?(view, "#step-up-prompt")

      view
      |> form("#step-up-form", %{totp_code: code(ctx.operator.email, step_up)})
      |> render_submit()
    end

    refute has_element?(view, "#step-up-prompt")
    view
  end

  describe "admin-console/FR-052/S1" do
    @describetag scenario: "admin-console/FR-052/S1"

    @tag given: [:tenant, :operator]
    test "the page sets the plan with a reason and shows the override", %{tenant: tenant} = ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants/#{tenant.id}")

      view |> element("#tenant-action-override_plan") |> render_click()
      submit(ctx, view, %{plan: "business", reason: "design partner"}, 1)

      assert %{
               plan: :business,
               plan_override: :business,
               plan_override_reason: "design partner"
             } = tenant(tenant)

      refute has_element?(view, "#action-dialog")
      assert has_element?(view, "#tenant-plan", "business")
      assert has_element?(view, "#tenant-plan", "design partner")
      assert has_element?(view, "#events", "design partner")
    end
  end

  describe "admin-console/FR-052/S2" do
    @describetag scenario: "admin-console/FR-052/S2"

    @tag subject: "admin-console/FR-052/S2/the-page-clears-the-override-and-stops"
    test "the page clears the override and stops showing it", ctx do
      tenant = overridden(:pro, "design partner")
      {:ok, view, _html} = live(ctx.conn, "/tenants/#{tenant.id}")
      assert has_element?(view, "#tenant-plan", "design partner")

      view |> element("#tenant-action-clear_plan_override") |> render_click()
      submit(ctx, view, %{reason: "contract ended"}, 1)

      assert %{plan_override: nil, plan_override_reason: nil} = tenant(tenant)
      refute has_element?(view, "#tenant-action-clear_plan_override")
      refute has_element?(view, "#tenant-plan", "design partner")
      assert has_element?(view, "#events", "contract ended")
    end

    @tag subject: "admin-console/FR-052/S2/a-tenant-with-no-override-offers-no"
    @tag given: [:tenant, :operator]
    test "a tenant with no override offers no clear", %{tenant: tenant} = ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants/#{tenant.id}")

      assert has_element?(view, "#tenant-action-override_plan")
      refute has_element?(view, "#tenant-action-clear_plan_override")
    end
  end

  describe "admin-console/FR-052/S3" do
    @describetag scenario: "admin-console/FR-052/S3"

    @tag subject: "admin-console/FR-052/S3/each-row-offers-what-its-standing-allows"
    @tag given: [:tenant, :operator]
    test "each row offers what its standing allows, and the house tenant nothing",
         %{tenant: plain} = ctx do
      {:ok, house} = Lagrange.Tenancy.provision_house_tenant(authorize?: false)
      held = overridden(:pro, "design partner")
      suspended = Generators.Tenancy.active_tenant()
      {:ok, _} = Lagrange.Tenancy.suspend_tenant(suspended, "chargeback", authorize?: false)

      {:ok, view, _html} = live(ctx.conn, "/tenants")

      for key <- ["override_plan", "clear_plan_override"],
          do: refute(offers?(view, key, house))

      assert offers?(view, "override_plan", plain)
      refute offers?(view, "clear_plan_override", plain)

      assert offers?(view, "override_plan", held)
      assert offers?(view, "clear_plan_override", held)

      assert offers?(view, "override_plan", suspended)
    end

    @tag subject: "admin-console/FR-052/S3/the-list-s-action-writes-the-override"
    @tag given: [:tenant, :operator]
    test "the list's action writes the override and the reason", %{tenant: tenant} = ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants")
      render_hook(view, "item-action", %{"action-key" => "override_plan", "item-id" => tenant.id})

      view
      |> form("#step-up-form", %{totp_code: code(ctx.operator.email, 1)})
      |> render_submit()

      view
      |> form("#action-confirm-modal form", %{change: %{plan: "pro", reason: "design partner"}})
      |> render_submit()

      assert %{plan_override: :pro, plan_override_reason: "design partner"} = tenant(tenant)
    end
  end

  describe "admin-console/FR-052/S4" do
    @describetag scenario: "admin-console/FR-052/S4"

    @tag given: [:tenant, :operator]
    test "no reason and no plan change nothing", %{tenant: tenant} = ctx do
      {:ok, view, _html} = live(ctx.conn, "/tenants/#{tenant.id}")

      view |> element("#tenant-action-override_plan") |> render_click()

      view |> form("#action-form", %{item: %{plan: "pro", reason: "  "}}) |> render_submit()
      assert has_element?(view, "#action-error", "Say why")
      refute has_element?(view, "#step-up-prompt")

      view
      |> form("#action-form", %{item: %{plan: "", reason: "design partner"}})
      |> render_submit()

      assert has_element?(view, "#action-error", "Choose a plan")
      refute has_element?(view, "#step-up-prompt")

      assert %{plan_override: nil, plan_override_reason: nil} = tenant(tenant)
    end
  end
end
