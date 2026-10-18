defmodule Axonn.ModelAccess.CredentialPlacementTest do
  @moduledoc """
  `Axonn.ModelAccess.Credential` is **public-schema** and must never become
  tenant-scoped.

  ## Why this test exists at all

  Directly parallel to `Axonn.Metering.PlacementTest`, and for a related but
  distinct reason worth stating separately rather than cross-referencing.

  Tenancy here is schema-per-tenant, and offboarding runs
  `DROP SCHEMA … CASCADE` (`drop_tenant_schema.ex:46`, wired at
  `tenant.ex:198`). A metering record in a tenant schema is destroyed when an
  invoice still needs reconstructing. A **credential** in a tenant schema is
  worse in a specific way: the row is our record of a live secret held at a
  third-party provider. Dropping it does not revoke anything. The key keeps
  working, and we lose both the ability to audit that it was revoked and the
  ability to prove it was not.

  **And no ordinary test would reveal it.** A tenant offboarded with no
  credentials passes whether the table was tenant-scoped or not; a tenant
  offboarded with credentials loses them silently, because `CASCADE` reports
  success. The only symptom is a security question nobody can answer months
  later. So the guard has to be structural, asserted against the DSL rather
  than against behaviour.

  ## Why the DSL, not grep

  `Ash.Resource.Info.multitenancy_strategy/1` reads the compiled DSL state, so
  it sees the strategy however it arrived — written literally, set through an
  extension, or inherited from a base resource. A grep for `multitenancy` sees
  only the first, and would report safety for the two ways a strategy is most
  likely to appear without anyone noticing.
  """
  use ExUnit.Case, async: true

  # Discovered, never listed -- a hand-maintained list would omit exactly the
  # resource someone adds without reading this file.
  defp model_access_resources do
    {:ok, modules} = :application.get_key(:axonn_model_access, :modules)

    modules
    |> Enum.filter(fn module ->
      match?(["Axonn", "ModelAccess" | _], Module.split(module))
    end)
    |> Enum.filter(fn module ->
      Code.ensure_loaded?(module) and Spark.Dsl.is?(module, Ash.Resource)
    end)
  end

  describe "no model-access resource is tenant-scoped (model-access/FR-004)" do
    @tag subject: "Axonn.ModelAccess/resource-under-axonn-modelaccess-declares"
    test "every resource under Axonn.ModelAccess declares no multitenancy strategy" do
      offenders =
        for resource <- model_access_resources(),
            strategy = Ash.Resource.Info.multitenancy_strategy(resource),
            not is_nil(strategy),
            do: {resource, strategy}

      assert offenders == [],
             """
             These model-access resources declare a multitenancy strategy:

               #{inspect(offenders)}

             `strategy :context` places the table inside the tenant schema, where
             `DROP SCHEMA … CASCADE` (drop_tenant_schema.ex:46) destroys it at
             offboarding. For a credential that is not deletion of a secret --
             it is deletion of our RECORD of a secret that still works at the
             provider. Revocation becomes unauditable and unprovable.

             Nothing else fails when this is wrong: offboarding reports success,
             and a tenant with no credentials passes either way.

             These resources are isolated by POLICY, not by placement. See
             sandbox/sandbox.ex:26-36 for the same trade-off and its reasoning.
             """
    end

    @tag subject: "Axonn.ModelAccess/guard-looking-something"
    test "the guard is looking at something" do
      # Without this, the test above passes vacuously if the discovery filter
      # silently stops matching -- the failure mode a structural guard has.
      resources = model_access_resources()

      refute resources == [],
             """
             No Ash resources were found under `Axonn.ModelAccess`.

             Either `Axonn.ModelAccess.Credential` has not been created yet
             (T056) -- in which case this failure is the expected TDD state --
             or the discovery filter above no longer matches it, in which case
             the placement assertion has been passing over an empty list.
             """
    end
  end

  # ⚠️ The second guard -- "no tenant migration references a model-access table"
  # -- is gone, with its subject.
end
