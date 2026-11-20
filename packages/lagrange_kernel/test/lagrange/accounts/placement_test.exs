defmodule Lagrange.Accounts.PlacementTest do
  @moduledoc """
  Identity is **not tenant-scoped** (017 `FR-041`).

  A user exists before any organization does, and belongs to several at once.
  A `multitenancy` block on `User`, `Token`, `Membership` or
  `Invitation` scopes identity itself to one organization, where:

  * the row is unreachable while building the very scope that would name the
    tenant, a bootstrapping loop; and
  * `Membership` — which organizations a user belongs to — could only be read
    from inside one of them.

  **And nothing else fails.** A single-organization suite passes identically
  either way; the defect's first symptom is a second organization. Same shape
  as `Lagrange.Metering.PlacementTest`.

  ## Why the DSL, not grep

  `Ash.Resource.Info.multitenancy_strategy/1` and
  `AshPostgres.DataLayer.Info.schema/1` read compiled DSL state, so they see the
  placement however it arrived — literally, through an extension, or from a
  base resource; a grep sees only the first. Both are checked, because neither
  implies the other: `schema "tenant_x"` in the `postgres` block moves the
  table with no `multitenancy` block at all.
  """
  use ExUnit.Case, async: true

  # The resources 017 names. Checked by name so that a resource which is
  # *renamed away* from this namespace still has to be dealt with here, and
  # checked only if it exists so that Phase 2 does not depend on Phases 4 and
  # 6 having been built.
  @named [
    Lagrange.Accounts.User,
    Lagrange.Accounts.Token,
    Lagrange.Accounts.Membership,
    Lagrange.Accounts.Invitation
  ]

  # Tenant-owned rows that live under `Lagrange.Accounts` because they hang off
  # an account, not because they are identity: neither exists before an
  # organization, and neither is read while building a scope. A member issues
  # an API token for one tenant (`accounts/FR-038`), and `:authenticate`
  # finds it before any tenant is known through `:by_secret_hash`, which
  # declares `multitenancy(:bypass)`. An idempotency key belongs to such a
  # token (`api/FR-003`). A bound session is a sign-in's stay in one
  # organization (`accounts/FR-066`), written once the organization is known.
  # An inbox entry is a notification kept for a member in one organization
  # (`accounts/FR-087`), written by the in-app channel once both are known.
  # Each keeps `tenant_id` as its tenant attribute.
  @tenant_owned %{
    Lagrange.Accounts.ApiToken => :attribute,
    Lagrange.Accounts.ApiIdempotencyKey => :attribute,
    Lagrange.Accounts.BoundSession => :attribute,
    Lagrange.Accounts.InboxEntry => :attribute
  }

  # Discovered, never listed. A hand-maintained list would omit exactly the
  # resource someone adds without reading this file -- which is the case the
  # test exists to catch.
  defp accounts_resources do
    {:ok, modules} = :application.get_key(:lagrange_kernel, :modules)

    modules
    |> Enum.filter(fn module ->
      match?(["Lagrange", "Accounts" | _], Module.split(module))
    end)
    |> Enum.filter(fn module ->
      Code.ensure_loaded?(module) and Spark.Dsl.is?(module, Ash.Resource)
    end)
  end

  describe "no identity resource is tenant-scoped" do
    @tag subject: "Lagrange.Accounts/resource-under-acme-accounts-declares"
    test "every resource under Lagrange.Accounts declares no multitenancy strategy" do
      offenders =
        for resource <- accounts_resources(),
            strategy = Ash.Resource.Info.multitenancy_strategy(resource),
            not is_nil(strategy),
            Map.get(@tenant_owned, resource) != strategy,
            do: {resource, strategy}

      assert offenders == [],
             """
             These identity resources declare a multitenancy strategy:

               #{inspect(offenders)}

             FR-041: identity is not tenant-scoped. A user exists before any
             organization and belongs to several at once, so any multitenancy
             strategy here scopes the account to one organization -- where the
             row is unreachable while building the very scope that would name
             the tenant, and where `Membership` can only be read from inside a
             tenant it is supposed to name. `strategy :context` additionally
             places the table in a per-tenant schema, which `tenancy/FR-001`
             forbids outright
             (openspec/adr/0003-two-planes-two-logical-databases.md).

             Nothing else fails: with one organization a scoped read and an
             unscoped one return the same rows. The first symptom is a second
             organization.

             These resources are isolated by POLICY, not by placement -- see
             T012, and sandbox/sandbox.ex:26-36 for the same trade-off.
             """
    end

    @tag subject: "Lagrange.Accounts/resource-under-acme-accounts-stores"
    test "every resource under Lagrange.Accounts stores its table in the public schema" do
      offenders =
        for resource <- accounts_resources(),
            schema = AshPostgres.DataLayer.Info.schema(resource),
            not is_nil(schema),
            do: {resource, AshPostgres.DataLayer.Info.table(resource), schema}

      assert offenders == [],
             """
             These identity resources name an explicit PostgreSQL schema:

               #{inspect(offenders)}

             `nil` here means the repository's default search path, which is the
             public schema. Naming a schema is the second way to land in a
             tenant's -- it needs no `multitenancy` block, so the assertion above
             passes over it, and it moves the table just the same.
             """
    end

    @tag subject: "Lagrange.Accounts/named-identity-resources-exist-among"
    test "the named identity resources that exist are among the ones discovered" do
      discovered = accounts_resources()
      existing = Enum.filter(@named, &Code.ensure_loaded?/1)

      missed = existing -- discovered

      assert missed == [],
             """
             These identity resources exist but were not discovered by the filter
             the assertions above run over:

               #{inspect(missed)}

             The placement assertions have been passing over them without looking
             at them. Fix the discovery filter -- do not add them to a list.
             """
    end

    @tag subject: "Lagrange.Accounts/guard-looking-something"
    test "the guard is looking at something" do
      # Without this, the assertions above pass vacuously -- and would keep
      # passing if the discovery filter silently stopped matching, which is the
      # failure mode a structural guard has.
      resources = accounts_resources()

      refute resources == [],
             """
             No Ash resources were found under `Lagrange.Accounts`.

             `User` and `Token` exist as of T001, so this is not the TDD state --
             the discovery filter above has stopped matching, and the placement
             assertions have been passing over an empty list.
             """

      # Named rather than merely counted: `User` and `Token` are the two that
      # exist today, and a filter that matched only, say, embedded resources
      # would satisfy `refute resources == []` while seeing neither.
      for resource <- [Lagrange.Accounts.User, Lagrange.Accounts.Token] do
        assert resource in resources,
               "`#{inspect(resource)}` was not discovered, so nothing above checked it"
      end
    end
  end
end
