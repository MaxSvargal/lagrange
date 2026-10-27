defmodule LagrangeAdminWeb.FirstScreensTest do
  use LagrangeAdminKit.ConnCase, async: true

  # guards: admin-console/FR-003 admin-console/FR-004 operators/FR-004

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  @moduletag given: [:operator]
  @moduletag signed_in: :operator
  setup do
    other = enrolled_operator()
    %{other: other}
  end

  defp refute_write_controls(html) do
    refute html =~ ~r/phx-click="[^"]*delete/i
    refute html =~ ~s|/edit"|
    refute html =~ ~s|/new"|
  end

  @tag subject: "LagrangeAdminWeb.HomeLive/home-shows-who-is-signed-in-their"
  test "home shows who is signed in, their sign-in and the way to each screen", ctx do
    {:ok, view, html} = live(ctx.conn, "/")
    assert html =~ to_string(ctx.operator.email)
    assert has_element?(view, "#recent-activity td", "sign_in")
    assert has_element?(view, ~s|a[href="/operators"]|)
    assert has_element?(view, ~s|a[href="/audit"]|)
  end

  @tag subject: "LagrangeAdminWeb.OperatorLive/the-operator-list-shows-every-operator-and"
  test "the operator list shows every operator, and no write control", ctx do
    {:ok, _view, html} = live(ctx.conn, "/operators")
    assert html =~ to_string(ctx.operator.email)
    assert html =~ to_string(ctx.other.email)
    refute_write_controls(html)
  end

  @tag subject: "LagrangeAdminWeb.AuditLive/the-audit-log-shows-the-operator-s"
  test "the audit log shows the operator's sign-in, and no write control", ctx do
    {:ok, _view, html} = live(ctx.conn, "/audit")
    assert html =~ "sign_in"
    assert html =~ to_string(ctx.operator.email)
    refute_write_controls(html)
  end

  # The rows alone: the filter form lists every operator and action too.
  defp rows(html) do
    [body] = Regex.run(~r{<tbody.*?</tbody>}s, html)
    body
  end

  @tag subject: "LagrangeAdminWeb.HomeLive/the-audit-log-filters-by-operator-and"
  test "the audit log filters by operator and by action", ctx do
    path = "/audit?" <> Plug.Conn.Query.encode(%{filters: %{operator_id: ctx.other.id}})
    {:ok, _view, html} = live(ctx.conn, path)
    assert rows(html) =~ to_string(ctx.other.email)
    refute rows(html) =~ to_string(ctx.operator.email)

    path = "/audit?" <> Plug.Conn.Query.encode(%{filters: %{action: "sign_in"}})
    {:ok, _view, html} = live(ctx.conn, path)
    assert rows(html) =~ "sign_in"
    refute rows(html) =~ "enroll"
  end

  @tag subject: "LagrangeAdminWeb.AuditLive/the-filters-offer-the-operators-and-actions"
  test "the filters offer the operators and actions the log holds", ctx do
    {:ok, view, _html} = live(ctx.conn, "/audit")
    html = render(view)
    assert html =~ "Any operator"
    assert html =~ ~s|value="#{ctx.other.id}"|
    assert html =~ ~s|value="sign_in"|
  end

  @tag subject: "LagrangeAdminWeb.AuditLive/the-tenant-filter-names-the-tenants-the"
  @tag given: [:tenant, :operator]
  test "the tenant filter names the tenants the log holds, and narrows to one",
       %{tenant: tenant} = ctx do
    {:ok, _event} =
      Lagrange.Operators.record_audit_event(
        %{
          operator_id: ctx.other.id,
          action: "suspend",
          target_type: "tenant",
          target_id: tenant.id,
          tenant_id: tenant.id
        },
        authorize?: false
      )

    {:ok, _view, html} = live(ctx.conn, "/audit")
    assert html =~ ~s|value="#{tenant.id}"|
    assert html =~ tenant.name

    path = "/audit?" <> Plug.Conn.Query.encode(%{filters: %{tenant_id: tenant.id}})
    {:ok, _view, html} = live(ctx.conn, path)
    assert rows(html) =~ "suspend"
    refute rows(html) =~ "sign_in"
  end
end
