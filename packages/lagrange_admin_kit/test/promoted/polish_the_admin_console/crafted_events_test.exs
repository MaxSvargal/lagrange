defmodule Lagrange.Promoted.PolishTheAdminConsole.CraftedEventsTest do
  @moduledoc """
  `{#admin-console/FR-014/S1}` -- a crafted event leaves an admin page as it
  was: still connected, still showing its heading, and no record changed.

  For every platform admin page, a property sends generated events: the
  page's own event names and names it has never heard of, each with params
  shaped as a browser sends them (string keys; string, map or list values)
  drawn from the keys the admin's pages read. A page must survive every one.

  "No record changed" is read from the audit log: every operator write to a
  record leaves an entry, so the entries other than reads and the operator's
  own acts must stay as they were.
  """
  use LagrangeAdminKit.ConnCase, async: true
  use ExUnitProperties

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  @moduletag scenario: "admin-console/FR-014/S1"

  @keys ~w(section slug action id page by key target action-key item item-id curate
           urls note meta enroll totp_code reason name)

  setup %{conn: conn} do
    operator = enrolled_operator()
    %{conn: sign_in(conn, operator)}
  end

  defp writes do
    Lagrange.Operators.AuditEvent
    |> Ash.read!(authorize?: false)
    |> Enum.reject(&(&1.action == "read" or &1.target_type == "operator"))
  end

  defp value do
    one_of([
      string(:printable, max_length: 16),
      map_of(string(:alphanumeric, max_length: 8), string(:printable, max_length: 8),
        max_length: 3
      ),
      list_of(string(:alphanumeric, max_length: 8), max_length: 3)
    ])
  end

  defp params, do: map_of(member_of(@keys), value(), max_length: 4)

  defp event(known) do
    unknown = string(:alphanumeric, min_length: 1, max_length: 12)
    if known == [], do: unknown, else: one_of([member_of(known), unknown])
  end

  defp survives(conn, path, heading, known) do
    {:ok, view, _html} = live(conn, path)
    before = writes()

    check all(event <- event(known), params <- params(), max_runs: 40) do
      try do
        render_hook(view, event, params)
      catch
        :exit, reason ->
          flunk("#{path} went down on #{inspect(event)} #{inspect(params)}: #{inspect(reason)}")
      end

      assert Process.alive?(view.pid)
      assert has_element?(view, heading)
    end

    assert writes() == before
  end

  @tag subject: "admin-console/FR-014/S1/the-home-page"
  test "the home page", %{conn: conn} do
    survives(conn, "/", "#signed-in-as", [])
  end

  @tag subject: "admin-console/FR-014/S1/a-tenant-s-page"
  @tag given: [:tenant]
  test "a tenant's page", %{conn: conn, tenant: tenant} do
    survives(
      conn,
      "/tenants/#{tenant.id}",
      "#tenant-name",
      ~w(more dialog dialog-cancel dialog-change dialog-submit item-action admin:step-up
           admin:step-up-cancel)
    )

    assert Ash.get!(Lagrange.Tenancy.Tenant, tenant.id, authorize?: false).state == :active
  end

  @tag subject: "admin-console/FR-014/S1/a-thread-s-page-and-a-run"
  @tag given: [:tenant, scope: :platform_admin]
  test "a thread's page and a run's page", %{conn: conn, scope: scope} do
    run = Lagrange.Engine.Test.Generators.Engine.run(scope: scope)

    survives(conn, "/threads/#{run.thread_id}", "#thread", [])
    survives(conn, "/runs/#{run.id}", "#run", ~w(more-events))
  end

  @tag subject: "admin-console/FR-014/S1/the-performance-page"
  test "the performance page", %{conn: conn} do
    survives(conn, "/performance", "#performance", [])
  end

  @tag subject: "admin-console/FR-014/S1/enrollment-on-a-dead-link"
  test "enrollment on a dead link", %{conn: conn} do
    survives(conn, "/enroll?token=dead", "#enroll-link-dead", ~w(validate enroll))
  end
end
