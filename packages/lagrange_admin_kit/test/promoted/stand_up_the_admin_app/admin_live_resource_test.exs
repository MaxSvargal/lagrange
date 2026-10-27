defmodule Lagrange.Promoted.StandUpTheAdminApp.AdminLiveResourceTest do
  @moduledoc """
  `admin-console/FR-003/S1` -- a crafted delete or bulk-delete event destroys
  nothing and tells the operator the action is not available.
  `admin-console/FR-004/S1` -- admin writes are the resource's named actions
  with the operator as actor, never a generic edit form.

  Every Backpex LiveResource compiled into `:lagrange_admin_kit` is graded, found by
  its behaviour, so a screen added by a later change is held to the same rule
  without editing this file. The operator list (`/operators`) is the live
  subject, since it is the one resource this change ships.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  require Ash.Query

  setup %{conn: conn} do
    operator = enrolled_operator()
    %{conn: sign_in(conn, operator), operator: load!(operator.email)}
  end

  defp load!(email) do
    {:ok, operator} = Lagrange.Operators.get_operator_by_email(email, authorize?: false)
    operator
  end

  defp live_resources do
    {:ok, modules} = :application.get_key(:lagrange_admin_kit, :modules)

    for module <- modules,
        Code.ensure_loaded?(module),
        Backpex.LiveResource in List.flatten(
          Keyword.get_values(module.module_info(:attributes), :behaviour)
        ) do
      module
    end
  end

  describe "admin-console/FR-003/S1" do
    @tag subject: "LagrangeAdminWeb.OperatorLive/crafted-delete-events-destroy-nothing-and-say"
    test "crafted delete events destroy nothing and say so", ctx do
      {:ok, view, _html} = live(ctx.conn, "/operators")

      for {event, params} <- [
            {"delete", %{"id" => ctx.operator.id}},
            {"bulk-delete", %{"ids" => [ctx.operator.id]}},
            {"item-action", %{"action-key" => "delete", "item-id" => ctx.operator.id}}
          ] do
        html = render_hook(view, event, params)
        assert html =~ ~r/not available/i, "#{event} did not tell the operator"
        assert Process.alive?(view.pid)
      end

      assert load!(ctx.operator.email)
    end

    @tag subject: "LagrangeAdminWeb.LiveResource/no-admin-resource-offers-delete"
    test "no admin resource offers delete", ctx do
      resources = live_resources()
      assert resources != [], "no Backpex LiveResource found in :lagrange_admin_kit"

      for module <- resources do
        refute module.can?(%{current_user: ctx.operator}, :delete, nil),
               "#{inspect(module)} allows delete"

        keys = module.item_actions(delete: %{}, edit: %{}, show: %{}) |> Keyword.keys()
        refute :delete in keys, "#{inspect(module)} offers a delete item action"
      end
    end
  end

  describe "admin-console/FR-004/S1" do
    @tag subject: "LagrangeAdminWeb.LiveResource/no-admin-resource-offers-a-generic-new"
    test "no admin resource offers a generic new or edit form", ctx do
      for module <- live_resources() do
        refute module.can?(%{current_user: ctx.operator}, :edit, nil),
               "#{inspect(module)} offers a generic edit form"

        refute module.can?(%{current_user: ctx.operator}, :new, nil),
               "#{inspect(module)} offers a generic new form"

        keys = module.item_actions(delete: %{}, edit: %{}, show: %{}) |> Keyword.keys()
        refute :edit in keys, "#{inspect(module)} offers the generic edit item action"
      end
    end

    @tag subject: "LagrangeAdminWeb.OperatorLive/the-operator-list-is-read-as-the"
    test "the operator list is read as the signed-in operator", ctx do
      {:ok, _view, html} = live(ctx.conn, "/operators")
      assert html =~ to_string(ctx.operator.email)

      # A tenant-scoped page's read leaves the hourly audit entry; the
      # cross-tenant operator list does not.
      refute Lagrange.Operators.AuditEvent
             |> Ash.Query.filter(operator_id == ^ctx.operator.id and action == "read")
             |> Ash.exists?(authorize?: false)
    end
  end
end
