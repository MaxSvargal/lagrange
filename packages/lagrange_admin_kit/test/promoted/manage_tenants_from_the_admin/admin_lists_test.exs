defmodule Lagrange.Promoted.ManageTenantsFromTheAdmin.ManageTenants.AdminListsTest do
  @moduledoc """
  `admin-console/FR-006/S1` -- searching the tenant list for a member's email
  lists the tenants that member belongs to, and no other.
  `admin-console/FR-006/S2` -- the house tenant is marked as the platform's own.
  `admin-console/FR-007/S1` -- opening a tenant's page records an operator
  read of that tenant.

  The operator is made and signed in with the admin app's own fixtures
  (`LagrangeAdminWeb.OperatorFixtures`); the list is searched through the index's
  own `search` parameter, as its search box sends it.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  require Ash.Query

  alias Lagrange.Operators.AuditEvent
  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp rows(html) do
    [body] = Regex.run(~r{<tbody.*?</tbody>}s, html)
    body |> String.split("<tr") |> tl()
  end

  defp row_for(html, name), do: Enum.find(rows(html), &(&1 =~ name))

  defp member_rows(view),
    do:
      view |> render() |> then(&Regex.scan(~r/id="members-[^"]+"/, &1)) |> length() |> Kernel.-(1)

  defp reads_of(tenant_id) do
    AuditEvent
    |> Ash.Query.filter(tenant_id == ^tenant_id and action == "read")
    |> Ash.read!(authorize?: false)
  end

  describe "admin-console/FR-006/S1" do
    @tag subject: "LagrangeAdminWeb.TenantLive/a-member-s-email-finds-the-tenants"
    @tag given: [:tenant, :operator]
    test "a member's email finds the tenants they belong to", %{conn: conn, tenant: mine} do
      {member, _password} = Generators.Accounts.confirmed_user()
      also_mine = Generators.Tenancy.active_tenant()
      other = Generators.Tenancy.active_tenant()
      Generators.Accounts.membership(member, mine)
      Generators.Accounts.membership(member, also_mine)

      {:ok, _view, html} =
        live(conn, "/tenants?" <> URI.encode_query(%{search: to_string(member.email)}))

      assert row_for(html, mine.name)
      assert row_for(html, also_mine.name)
      refute row_for(html, other.name)
    end

    @tag subject: "LagrangeAdminWeb.TenantLive/the-tenant-s-name-finds-it-too"
    @tag given: [:tenant, :operator]
    test "the tenant's name finds it too", %{conn: conn, tenant: tenant} do
      other = Generators.Tenancy.active_tenant()

      {:ok, _view, html} = live(conn, "/tenants?" <> URI.encode_query(%{search: tenant.name}))

      assert row_for(html, tenant.name)
      refute row_for(html, other.name)
    end
  end

  describe "admin-console/FR-006/S2" do
    @tag subject: "LagrangeAdminWeb.TenantLive/the-house-tenant-carries-the-platform-s"
    @tag given: [:tenant, :operator]
    test "the house tenant carries the platform's badge; a customer's does not",
         %{conn: conn, tenant: customer} do
      {:ok, house} = Lagrange.Tenancy.provision_house_tenant(authorize?: false)
      {:ok, _view, html} = live(conn, "/tenants")

      assert row_for(html, house.name) =~ "Platform"
      refute row_for(html, customer.name) =~ "Platform"
    end
  end

  describe "admin-console/FR-059" do
    @tag subject: "LagrangeAdminWeb.TenantLive.Page/a-tenant-s-members-come-a-page-at-a-time"
    @tag given: [:tenant, :operator]
    test "a tenant with 21 members shows 20, then the 21st, then no more button", %{
      conn: conn,
      tenant: tenant
    } do
      for _ <- 1..21 do
        {member, _password} = Generators.Accounts.confirmed_user()
        Generators.Accounts.membership(member, tenant)
      end

      {:ok, view, _html} = live(conn, "/tenants/#{tenant.id}")
      assert member_rows(view) == 20
      assert has_element?(view, "#members button[phx-click=more]")

      view |> element("#members button[phx-click=more]") |> render_click()
      assert member_rows(view) == 21
      refute has_element?(view, "#members button[phx-click=more]")
    end
  end

  describe "admin-console/FR-007/S1" do
    @tag subject: "LagrangeAdminWeb.TenantLive.Page/opening-a-tenant-s-page-records-the"
    @tag given: [:tenant, :operator]
    test "opening a tenant's page records the operator's read", %{
      conn: conn,
      operator: op,
      tenant: tenant
    } do
      other = Generators.Tenancy.active_tenant()
      assert reads_of(tenant.id) == []

      {:ok, _view, html} = live(conn, "/tenants/#{tenant.id}")
      assert html =~ tenant.name

      assert [read] = reads_of(tenant.id)
      assert read.operator_id == op.id
      assert reads_of(other.id) == []
    end
  end
end
