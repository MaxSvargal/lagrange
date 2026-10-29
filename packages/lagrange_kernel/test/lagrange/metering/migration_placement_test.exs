defmodule Lagrange.Metering.MigrationPlacementTest do
  @moduledoc """
  No migration anywhere creates a table in a tenant schema (`tenancy/FR-001`,
  015 T008, `FR-029`).

  ## ⚠️ What this guard used to be

  It listed metering's three tables and asserted that no file under
  `priv/repo/tenant_migrations/` mentioned one of them, because a metering table
  created inside a tenant schema was destroyed by `DROP SCHEMA … CASCADE` at
  offboarding — the exact moment `FR-029` requires the record survive.

  `tenancy/FR-001` retired per-tenant schemas
  (`openspec/adr/0003-two-planes-two-logical-databases.md`), which makes the
  narrow question moot and a wider one answerable: **no** table may be created
  in a tenant schema now, so the guard no longer needs a list of tables to
  protect and cannot be short by one. A migration reappearing there is the
  failure, whatever it names.

  ## Why it looks at the filesystem

  Migrations are scripts, not DSL — there is no compiled state to interrogate.
  `mix ash.codegen` chooses `tenant_migrations/` or `migrations/` from the
  resource state at the time it runs, so a resource that acquires a
  `multitenancy do strategy :context end` block puts a file here without anyone
  deciding to, and this is where that shows up.

  `placement_test.exs` asserts the same thing from the other side, on the DSL.
  Both are kept: the DSL guard catches the declaration, this one catches a
  migration left behind by a declaration that has since been removed.
  """
  use ExUnit.Case, async: true

  @tenant_migrations Path.join([
                       __DIR__,
                       "..",
                       "..",
                       "..",
                       "..",
                       "..",
                       "apps",
                       "axonn",
                       "priv",
                       "repo",
                       "tenant_migrations"
                     ])
                     |> Path.expand()

  describe "nothing is created in a tenant schema (`tenancy/FR-001`)" do
    @tag subject: "Lagrange.Metering/tenant-migrations"
    test "there are no tenant migrations at all" do
      found = Path.wildcard(Path.join(@tenant_migrations, "*.exs"))

      assert found == [],
             """
             Tenant migrations exist:

               #{inspect(Enum.map(found, &Path.basename/1))}

             `tenancy/FR-001` forbids per-tenant schemas on the platform plane
             (openspec/adr/0003-two-planes-two-logical-databases.md), so a file
             here creates a table nothing will ever run, or -- worse -- brings
             back the schema fan-out that ran it.

             This is almost always `mix ash.codegen` following a resource that
             declares `multitenancy do strategy :context end`. Fix the resource
             (placement_test.exs asserts the same thing on the DSL) and move the
             migration to apps/axonn/priv/repo/migrations/.
             """
    end
  end
end
