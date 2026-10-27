defmodule Lagrange.Metering.PlacementTest do
  @moduledoc """
  Metering resources are **public-schema** and must never become tenant-scoped
  (`FR-029`, data-model.md *The placement decision*).

  ## Why this test exists at all

  A metering row scoped to a tenant by any strategy is a row an offboarded
  tenant's absence hides, and `FR-029` requires it be readable after the tenant
  is not: the record of what a tenant consumed is most needed *after* they
  leave, in a billing dispute.

  **No ordinary test would reveal it.** A tenant offboarded with rows loses
  sight of them silently, because offboarding reports success; the only
  symptom is an invoice that cannot be reconstructed months later. So the
  guard is structural, asserted against the DSL.

  Fault caught: a `multitenancy` block on any `Lagrange.Metering` resource, which
  compiles cleanly and passes every functional test.

  ## Why the DSL, not grep

  `Ash.Resource.Info.multitenancy_strategy/1` reads the compiled DSL state, so
  it sees the strategy however it arrived — written literally, set through an
  extension, or inherited from a base resource. A grep for `multitenancy` sees
  only the first, and would report safety for the two ways a strategy is most
  likely to appear without anyone noticing.
  """
  use ExUnit.Case, async: true

  # Discovered, never listed. A hand-maintained list would omit exactly the
  # resource someone adds without reading this file -- which is the case the
  # test exists to catch.
  defp metering_resources do
    {:ok, modules} = :application.get_key(:lagrange_platform, :modules)

    modules
    |> Enum.filter(fn module ->
      match?(["Lagrange", "Metering" | _], Module.split(module))
    end)
    |> Enum.filter(fn module ->
      Code.ensure_loaded?(module) and Spark.Dsl.is?(module, Ash.Resource)
    end)
  end

  describe "no metering resource is tenant-scoped" do
    @tag subject: "Lagrange.Metering/resource-under-axonn-metering-declares"
    test "every resource under Lagrange.Metering declares no multitenancy strategy" do
      offenders =
        for resource <- metering_resources(),
            strategy = Ash.Resource.Info.multitenancy_strategy(resource),
            not is_nil(strategy),
            do: {resource, strategy}

      assert offenders == [],
             """
             These metering resources declare a multitenancy strategy:

               #{inspect(offenders)}

             A metering row scoped to a tenant is a row that goes with the
             tenant, at the exact moment FR-029 requires the record survive --
             the consumption of a tenant who has left is what a billing dispute
             is about. `strategy :context` is forbidden outright besides, by
             `tenancy/FR-001`
             (openspec/adr/0003-two-planes-two-logical-databases.md).

             Nothing else fails when this is wrong: offboarding reports success,
             and a tenant with no metering rows passes either way. The symptom is
             an invoice that cannot be reconstructed after the tenant is gone.

             These resources are isolated by POLICY, not by placement. See
             sandbox/sandbox.ex:26-36 for the same trade-off and its reasoning.
             """
    end

    @tag subject: "Lagrange.Metering/guard-looking-something"
    test "the guard is looking at something" do
      # Without this, the test above passes vacuously before any resource
      # exists -- and would keep passing if the discovery filter silently
      # stopped matching, which is the failure mode a structural guard has.
      resources = metering_resources()

      refute resources == [],
             """
             No Ash resources were found under `Lagrange.Metering`.

             Either the resources have not been created yet (T010, T018, T064) --
             in which case this failure is the expected TDD state -- or the
             discovery filter above no longer matches them, in which case the
             placement assertion has been passing over an empty list.
             """
    end
  end
end
