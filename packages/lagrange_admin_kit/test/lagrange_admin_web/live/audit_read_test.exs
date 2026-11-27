defmodule LagrangeAdminWeb.AuditReadTest do
  @moduledoc "`operators/FR-020`: opening the audit log leaves a read of its own."
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  require Ash.Query

  alias Lagrange.Operators.AuditEvent

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp reads(operator) do
    AuditEvent
    |> Ash.Query.filter(operator_id == ^operator.id and action == "read")
    |> Ash.read!(authorize?: false)
  end

  @tag scenario: "operators/FR-020/S4"
  test "opening the audit log leaves one read entry, once an hour", ctx do
    {:ok, _view, _html} = live(ctx.conn, "/audit")
    assert [%{target_id: "/audit", tenant_id: nil}] = reads(ctx.operator)

    {:ok, _view, _html} = live(ctx.conn, "/audit")
    assert [_one] = reads(ctx.operator)
  end

  @tag scenario: "operators/FR-020/S5"
  test "opening one entry's page leaves one read entry for it", ctx do
    [entry | _] =
      AuditEvent
      |> Ash.Query.filter(operator_id == ^ctx.operator.id)
      |> Ash.read!(authorize?: false)

    path = "/audit/#{entry.id}/show"
    {:ok, _view, _html} = live(ctx.conn, path)
    assert Enum.any?(reads(ctx.operator), &match?(%{target_id: ^path, tenant_id: nil}, &1))
  end
end
