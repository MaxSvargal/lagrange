# Promoted from openspec/changes/admin-screens-state-the-override-and-survive-bad-input/contract/tenant_list_states_the_override_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.AdminScreensStateTheOverrideAndSurviveBadInput.TenantListStatesTheOverrideTest do
  @moduledoc """
  `admin-console/FR-056/S1` -- the tenant list marks a tenant whose plan an
  operator set, with the reason as the mark's title, and a tenant with none
  shows its plan alone.
  `admin-console/FR-056/S2` -- once the override is cleared the mark is gone.

  Driven through the list with `Phoenix.LiveViewTest`; the override is made as
  an operator makes it, through the domain's action.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Lagrange.Platform.TestSupport.Generators

  @mark "Set by an operator"

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp overridden(plan, reason) do
    tenant = Generators.Tenancy.active_tenant()

    {:ok, tenant} =
      Lagrange.Tenancy.override_tenant_plan(tenant, plan, reason,
        actor: Generators.Accounts.platform_admin()
      )

    tenant
  end

  defp row_text(view, tenant) do
    view
    |> render()
    |> LazyHTML.from_document()
    |> LazyHTML.query("table tbody tr")
    |> Enum.map(&LazyHTML.text/1)
    |> Enum.find(&String.contains?(&1, tenant.name))
  end

  describe "admin-console/FR-056/S1" do
    @describetag scenario: "admin-console/FR-056/S1"

    @tag given: [:tenant, :operator]
    test "an overridden tenant is marked and a plain one is not", %{conn: conn, tenant: plain} do
      held = overridden(:business, "design partner grant")
      {:ok, view, html} = live(conn, "/tenants")

      held_row = row_text(view, held)
      assert held_row =~ "business"
      assert held_row =~ @mark
      assert html =~ ~s(title="design partner grant")

      plain_row = row_text(view, plain)
      assert plain_row =~ "free"
      refute plain_row =~ @mark
    end
  end

  describe "admin-console/FR-056/S2" do
    @describetag scenario: "admin-console/FR-056/S2"

    test "a cleared override is no longer marked", %{conn: conn} do
      held = overridden(:pro, "design partner grant")

      {:ok, view, _html} = live(conn, "/tenants")
      assert row_text(view, held) =~ @mark

      {:ok, _tenant} =
        Lagrange.Tenancy.clear_tenant_plan_override(held, %{reason: "contract ended"},
          actor: Generators.Accounts.platform_admin()
        )

      {:ok, view, _html} = live(conn, "/tenants")
      refute row_text(view, held) =~ @mark
    end
  end
end
