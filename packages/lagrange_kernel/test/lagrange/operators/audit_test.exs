defmodule Lagrange.Operators.AuditTest do
  @moduledoc """
  `Lagrange.Operators.Audit.record_read/3`: one read entry per operator, path,
  tenant and hour, written past the append-only
  trigger without an `UPDATE`.
  """
  use Lagrange.Platform.DataCase, async: true

  # guards: operators/FR-004

  require Ash.Query

  alias Lagrange.Operators.Audit
  alias Lagrange.Operators.AuditEvent

  setup do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Lagrange.Operators.create_operator(email, authorize?: false)
    %{operator: operator}
  end

  defp reads(operator) do
    AuditEvent
    |> Ash.Query.filter(operator_id == ^operator.id and action == "read")
    |> Ash.read!(authorize?: false)
  end

  @tag subject: "Lagrange.Operators.Audit/reread-within-hour-writes-nothing"
  test "a reread within the hour writes nothing", %{operator: operator} do
    tenant_id = Ash.UUID.generate()

    assert :ok = Audit.record_read(operator, "/tenants/x", tenant_id)
    assert :ok = Audit.record_read(operator, "/tenants/x", tenant_id)

    assert [event] = reads(operator)
    assert event.target_type == "page"
    assert event.target_id == "/tenants/x"
    assert event.tenant_id == tenant_id
    assert %DateTime{minute: 0, second: 0} = event.read_hour
  end

  @tag subject: "Lagrange.Operators.Audit/path-tenant-owns-recorded-once"
  test "a path no tenant owns is recorded once too", %{operator: operator} do
    assert :ok = Audit.record_read(operator, "/audit", nil)
    assert :ok = Audit.record_read(operator, "/audit", nil)

    assert [_event] = reads(operator)
  end

  @tag subject: "Lagrange.Operators.Audit/another-path-tenant-entry"
  test "another path or tenant is its own entry", %{operator: operator} do
    tenant_id = Ash.UUID.generate()

    assert :ok = Audit.record_read(operator, "/tenants/x", tenant_id)
    assert :ok = Audit.record_read(operator, "/tenants/y", tenant_id)
    assert :ok = Audit.record_read(operator, "/tenants/x", Ash.UUID.generate())

    assert length(reads(operator)) == 3
  end
end
