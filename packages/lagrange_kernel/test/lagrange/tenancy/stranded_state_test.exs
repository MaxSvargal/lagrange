defmodule Lagrange.Tenancy.StrandedStateTest do
  @moduledoc """
  `Lagrange.Tenancy.stranded_tenant_reports/1` reads only `:provisioning` rows and
  evaluates `Lagrange.Tenancy.Stranded` over them. That database filter is sound
  only while no other state can satisfy either reported condition, and this is
  the test that says so. A state added to `Tenant` that can is a filter that
  silently hides wreckage, so the states are read off the resource rather than
  listed here.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- only a provisioning tenant can be reported stranded

  alias Lagrange.Tenancy.Stranded
  alias Lagrange.Tenancy.Tenant

  # Wreckage in every respect but the state: long past the grace period, with a
  # claim that ran out and was never released.
  defp row(state) do
    %{
      state: state,
      inserted_at: DateTime.add(DateTime.utc_now(), -30, :day),
      provision_claim_expires_at: DateTime.add(DateTime.utc_now(), -29, :day)
    }
  end

  @tag subject: "Lagrange.Tenancy.Stranded/state-provisioning-reported-stranded"
  test "🔒 no state but :provisioning can be reported stranded" do
    states = Ash.Resource.Info.attribute(Tenant, :state).constraints[:one_of]

    # The fixture is wreckage-shaped, so a `false` below is the state's doing.
    assert Stranded.abandoned_provision?(row(:provisioning))
    assert Stranded.claim_expired_unreleased?(row(:provisioning))

    for state <- states -- [:provisioning] do
      refute Stranded.abandoned_provision?(row(state)), "#{state} reads as abandoned"
      refute Stranded.claim_expired_unreleased?(row(state)), "#{state} reads as claim-expired"
    end
  end
end
