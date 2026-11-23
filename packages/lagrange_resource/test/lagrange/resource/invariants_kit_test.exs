defmodule Lagrange.Resource.InvariantsKitTest do
  @moduledoc "`testing/FR-1050`: every declared invariant gets a derived property test."
  use Lagrange.Resource.Test.DataCase, async: true
  use ExUnitProperties

  alias Lagrange.Resource.Test.InvariantFixtures.{Grant, Inputs, SettledGrant, StrippedGrant}
  alias Lagrange.Resource.Test.Invariants

  describe "testing/FR-1050/S1 a refusing resource" do
    use Invariants,
      resource: Grant,
      tenant: {Inputs, :tenant},
      inputs: %{pay_from: {Inputs, :pay_from}}
  end

  for {enforcement, tenant} <- [report: :tenant, refuse: :refusing] do
    @tag scenario: "testing/FR-1050/S1"
    @tag subject: "testing/FR-1050/S1/a-tenant-that-says-#{inspect(enforcement)}"
    property "a tenant that says #{inspect(enforcement)} agrees with the scan" do
      check all(run <- Invariants.runs(SettledGrant, :settled), max_runs: Invariants.max_runs()) do
        Invariants.run!(SettledGrant, :settled, run, tenant: {Inputs, unquote(tenant)})
      end
    end
  end

  @tag scenario: "testing/FR-1050/S1"
  @tag subject: "testing/FR-1050/S1/a-resource-that-lost-its-check-fails-naming"
  test "a resource that lost its check fails naming the invariant" do
    assert {:error, %{original_failure: message}} =
             StreamData.check_all(
               Invariants.runs(StrippedGrant, :never_overdrawn),
               [initial_seed: :os.timestamp(), max_runs: Invariants.max_runs()],
               &contradicted/1
             )

    assert message =~ "invariant :never_overdrawn of #{inspect(StrippedGrant)}"
    assert message =~ "committed a broken row the action touched"
  end

  defp contradicted(run) do
    Invariants.run!(StrippedGrant, :never_overdrawn, run, tenant: {Inputs, :tenant})
    {:ok, run}
  rescue
    error in ExUnit.AssertionError -> {:error, error.message}
  end
end
