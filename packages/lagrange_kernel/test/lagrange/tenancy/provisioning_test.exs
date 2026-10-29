defmodule Lagrange.Tenancy.ProvisioningTest do
  @moduledoc """
  Provisioning yields a distinct, immediately writable tenant, and does so
  idempotently under concurrent duplicate attempts (`tenancy/FR-001`, spec
  Edge Cases).

  Tenants share tables (`openspec/adr/0003-two-planes-two-logical-databases.md`),
  so provisioning creates no schema at all, under any name. A tenant that
  reaches `active` can write straight away; that fails if the shared table or
  the attribute scoping is wrong.
  """
  use Lagrange.Platform.DataCase, async: true
  import Lagrange.Platform.TestSupport.Helpers, only: [tenant_schema_count: 0]

  alias Lagrange.Scope
  alias Lagrange.Tenancy
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.Notes

  describe "separation without schemas (`tenancy/FR-001`)" do
    @tag subject: "Lagrange.Tenancy/tenant-distinct-neither-gets-schema"
    test "each tenant is distinct and neither gets a schema" do
      a = Ash.Generator.generate(Generators.Tenancy.tenant())
      b = Ash.Generator.generate(Generators.Tenancy.tenant())

      refute a.id == b.id

      assert tenant_schema_count() == 0,
             """
             Provisioning created #{tenant_schema_count()} tenant schema(s).

             `tenancy/FR-001` forbids per-tenant schemas on the platform plane
             (openspec/adr/0003-two-planes-two-logical-databases.md). Tenants are
             separated by attribute and policy; a schema here means the
             `CREATE SCHEMA` step has come back.
             """
    end

    @tag subject: "Lagrange.Tenancy/tenant-writable-moment-active-fr"
    test "a tenant is writable the moment it is active (FR-023d)" do
      {tenant, scope} = Generators.Tenancy.tenant_with_scope()

      assert tenant.state == :active
      assert {:ok, note} = Notes.create_note("first", scope: scope)
      assert note.tenant_id == tenant.id

      # And the write is reachable only through that tenant's scope.
      {_other, other_scope} = Generators.Tenancy.tenant_with_scope()
      assert {:ok, []} = Notes.list_notes(scope: other_scope)

      # ⚠️ Compared by id: an Ash struct's unprinted `__metadata__` differs
      # between a create's result and the row read back, so `[^note]` fails.
      assert {:ok, [read_back]} = Notes.list_notes(scope: scope)
      assert read_back.id == note.id
      assert {:ok, _} = Scope.for_tenant(tenant)
    end
  end

  # Names are unique per founder (`tenancy/FR-013`).
  describe "duplicate provisioning (spec Edge Cases)" do
    @tag subject: "Lagrange.Tenancy/founder-duplicate-name-refused-rather"
    test "a founder's duplicate name is refused rather than creating a second store" do
      admin = Generators.Accounts.platform_admin()
      {founder, _} = Generators.Accounts.user()
      founded = %{created_by_id: founder.id}
      name = "dup-#{System.unique_integer([:positive])}"

      {:ok, first} = Tenancy.provision_tenant(name, founded, actor: admin)

      assert {:error, %Ash.Error.Invalid{}} =
               Tenancy.provision_tenant(name, founded, actor: admin)

      {:ok, all} = Tenancy.list_tenants(actor: admin)
      assert [survivor] = Enum.filter(all, &(&1.name == name))

      # ⚠️ The refusal must not disturb the winner's row: the loser must not
      # have taken the name with it, nor replaced the row holding it.
      assert survivor.id == first.id
      assert survivor.state == first.state
    end

    @tag subject: "Lagrange.Tenancy/founder-concurrent-duplicate-attempts-yield"
    test "a founder's concurrent duplicate attempts yield exactly one tenant" do
      admin = Generators.Accounts.platform_admin()
      {founder, _} = Generators.Accounts.user()
      name = "race-#{System.unique_integer([:positive])}"

      results =
        1..5
        |> Task.async_stream(
          fn _ -> Tenancy.provision_tenant(name, %{created_by_id: founder.id}, actor: admin) end,
          timeout: :infinity,
          max_concurrency: 5
        )
        |> Enum.map(fn {:ok, result} -> result end)

      successes = Enum.filter(results, &match?({:ok, _}, &1))

      assert length(successes) == 1

      {:ok, all} = Tenancy.list_tenants(actor: admin)
      assert Enum.count(all, &(&1.name == name)) == 1
    end
  end
end
