defmodule Lagrange.Tenancy.IsolationTest do
  @moduledoc """
  The *Isolation review* gate: a change touching tenant context propagation
  must "include tests that attempt the cross-tenant access being prevented".
  Asserting that A sees A's rows is not sufficient — these tests **attempt** to
  reach B from A's scope and require the attempt to come back empty (002
  SC-001, SC-002).
  """
  # Sync: shared_sandbox -- renames the shared store's table for the whole database.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Scope
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.Notes

  describe "cross-tenant reads (SC-001, FR-002)" do
    @tag subject: "Lagrange.Tenancy/scope-tenant-read-tenant-b"
    test "a scope for tenant A cannot read tenant B's records" do
      {tenant_a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {tenant_b, scope_b} = Generators.Tenancy.tenant_with_scope()

      refute tenant_a.id == tenant_b.id

      {:ok, _} = Notes.create_note("a-only", scope: scope_a)
      {:ok, _} = Notes.create_note("b-only", scope: scope_b)

      # The adversarial half: hold A's scope and *attempt* to reach B's data.
      {:ok, seen_by_a} = Notes.list_notes(scope: scope_a)

      bodies = Enum.map(seen_by_a, & &1.body)
      assert bodies == ["a-only"]
      refute "b-only" in bodies
    end

    @tag subject: "Lagrange.Tenancy/fetching-b-record-primary-key"
    test "fetching B's record by its primary key from A's scope returns nothing" do
      {_a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {_b, scope_b} = Generators.Tenancy.tenant_with_scope()

      {:ok, b_note} = Notes.create_note("b-secret", scope: scope_b)

      # Knowing the exact id must not be enough -- isolation is in the schema,
      # not in a filter that a known id could sidestep.
      assert {:error, %Ash.Error.Invalid{}} = Notes.get_note(b_note.id, scope: scope_a)
    end

    @tag subject: "Lagrange.Tenancy/write-scope-invisible-b-scope"
    test "a write in A's scope is invisible in B's scope" do
      {_a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {_b, scope_b} = Generators.Tenancy.tenant_with_scope()

      {:ok, _} = Notes.create_note("written-by-a", scope: scope_a)

      assert {:ok, []} = Notes.list_notes(scope: scope_b)
    end
  end

  describe "un-scoped access (SC-002, FR-003)" do
    @tag subject: "Lagrange.Tenancy/tenant-scoped-read-scope-raises"
    test "a tenant-scoped read with no scope raises rather than returning data" do
      {_tenant, scope} = Generators.Tenancy.tenant_with_scope()
      {:ok, _} = Notes.create_note("some-note", scope: scope)

      # No fallback, no default tenant: the raise *is* the enforcement of FR-003.
      assert_raise Ash.Error.Invalid, fn ->
        Notes.list_notes!()
      end
    end

    @tag subject: "Lagrange.Tenancy/tenant-scoped-write-scope-raises"
    test "a tenant-scoped write with no scope raises" do
      assert_raise Ash.Error.Invalid, fn ->
        Notes.create_note!("orphan")
      end
    end
  end

  describe "unreachable store (spec Edge Cases)" do
    # ⚠️ A read against a store that is not there must fail, not answer `[]`:
    # an empty list is indistinguishable from correct isolation.
    #
    # The shared table is the store, so the table goes
    # missing. It is renamed rather than dropped: reversible in `on_exit`, keeps
    # the rows, and an uncommitted `ALTER TABLE` rolls back with the test even if
    # `on_exit` never runs. The module is `async: false`, so no other test reads
    # this table while it is renamed: ExUnit finishes every async module first.
    @tag subject: "Lagrange.Tenancy/operating-against-store-fails-loudly"
    test "operating against a store that is not there fails loudly" do
      {_tenant, scope} = Generators.Tenancy.tenant_with_scope()
      {:ok, _} = Notes.create_note("present", scope: scope)

      Ecto.Adapters.SQL.query!(
        Lagrange.Platform.TestRepo,
        "ALTER TABLE tenant_notes RENAME TO tenant_notes_gone",
        []
      )

      on_exit(fn ->
        Ecto.Adapters.SQL.query!(
          Lagrange.Platform.TestRepo,
          "ALTER TABLE IF EXISTS tenant_notes_gone RENAME TO tenant_notes",
          []
        )
      end)

      # Must fail, never answer `[]` -- which would read as "this tenant has no
      # notes" to every caller.
      assert {:error, _} = Notes.list_notes(scope: scope)
    end
  end

  describe "scope construction is the only entry point (FR-004)" do
    @tag subject: "Lagrange.Tenancy/axonn-scope-exposes-ambient-accessor"
    test "Lagrange.Scope exposes no ambient accessor" do
      exported = Lagrange.Scope.__info__(:functions) |> Keyword.keys() |> Enum.uniq()

      refute :current in exported
      refute :current_scope in exported
      refute :get in exported
      refute :put in exported
    end

    @tag subject: "Lagrange.Tenancy/scope-built-stale-struct-re"
    test "a scope built from a stale struct re-reads the tenant's state" do
      {tenant, _scope} = Generators.Tenancy.tenant_with_scope()
      admin = Generators.Accounts.platform_admin()

      # Suspend after the struct was captured.
      {:ok, _} = Lagrange.Tenancy.suspend_tenant(tenant, "billing", actor: admin)

      # The stale struct still says :active; scope construction must not trust it.
      assert tenant.state == :active
      assert {:error, :tenant_suspended} = Scope.for_tenant(tenant)
    end
  end
end
