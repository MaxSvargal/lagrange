defmodule Lagrange.ScopeReadAccessTest do
  @moduledoc """
  A suspended tenant reads through a read-only scope and writes through none
  (`platform/FR-246`).
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.Notes
  alias Lagrange.Platform.TestSupport.TenantNote
  alias Lagrange.Scope
  alias Lagrange.Tenancy

  defp suspended_with_note do
    admin = Generators.Accounts.platform_admin()
    {tenant, write_scope} = Generators.Tenancy.tenant_with_scope()
    note = Notes.create_note!("kept", scope: write_scope)
    {:ok, _} = Tenancy.suspend_tenant(tenant, "non-payment", actor: admin)
    %{tenant: tenant, note: note, admin: admin}
  end

  defp bodies(tenant_id) do
    TenantNote
    |> Ash.read!(Scope.system_opts(tenant_id))
    |> Enum.map(& &1.body)
    |> Enum.sort()
  end

  @tag subject: "platform/FR-246/S1"
  test "a suspended tenant reads its rows through a read-only scope" do
    %{tenant: tenant, note: note, admin: admin} = suspended_with_note()

    assert {:ok, scope} = Scope.for_tenant(tenant.id, access: :read, actor: admin)
    assert Scope.tenant_id(scope) == tenant.id
    assert [%{id: id, body: "kept"}] = Notes.list_notes!(scope: scope)
    assert id == note.id
  end

  @tag subject: "platform/FR-246/S2"
  test "a create and an update under a read-only scope are refused and change no row" do
    %{tenant: tenant, note: note, admin: admin} = suspended_with_note()
    {:ok, scope} = Scope.for_tenant(tenant.id, access: :read, actor: admin)

    assert {:error, created} = Notes.create_note("new", scope: scope)
    assert_read_only(created, tenant.id)

    assert {:error, updated} =
             note
             |> Ash.Changeset.for_update(:update, %{body: "changed"}, scope: scope)
             |> Ash.update()

    assert_read_only(updated, tenant.id)

    assert bodies(tenant.id) == ["kept"]
  end

  @tag subject: "platform/FR-246/S3"
  test "the read option opens no state but suspended" do
    admin = Generators.Accounts.platform_admin()

    {:ok, offboarding} = Tenancy.offboard_tenant(Generators.Tenancy.active_tenant(), actor: admin)
    assert {:error, :tenant_offboarding} = Scope.for_tenant(offboarding.id, access: :read)

    %{tenant: suspended} = suspended_with_note()
    assert {:error, :tenant_suspended} = Scope.for_tenant(suspended.id)
  end

  defp assert_read_only(error, tenant_id) do
    assert %Ash.Error.Forbidden{errors: errors} = error

    assert Enum.any?(
             errors,
             &match?(%Scope.ReadOnly{tenant_id: ^tenant_id, state: :suspended}, &1)
           ),
           "expected a read-only refusal naming #{tenant_id} and :suspended, got #{inspect(errors)}"
  end
end
