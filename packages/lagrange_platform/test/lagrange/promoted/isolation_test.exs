defmodule Lagrange.Promoted.GiveThePlatformATestKit.IsolationTest do
  @moduledoc """
  Promoted out of the archived change give-the-platform-a-test-kit.

  `platform/FR-005/S1` -- every case is a tenant-scoped resource and an action it has.
  `platform/FR-005/S2` -- a resource that does not concern the tenant has no case.
  `platform/FR-006/S1` -- a tenant-scoped resource is isolated.
  `platform/FR-006/S2` -- the check sees a leak.
  `platform/FR-007/S1` -- an exception needs a reason.
  `platform/FR-007/S2` -- the configured domains leave nothing uncovered.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Resource.Test.Isolation
  alias Lagrange.Resource.TenantIsolation

  defp domains, do: Lagrange.Config.ash_domains(:lagrange_platform)

  defp first_read_case do
    domains()
    |> Enum.flat_map(&Isolation.cases/1)
    |> Enum.find(fn {resource, kind} ->
      kind == :read and Ash.Resource.Info.multitenancy_strategy(resource) == nil
    end)
  end

  @tag subject: "Lagrange.Resource.TenantIsolation/each-case-pairs-recognised-resource"
  test "each case pairs a recognised resource with a primary action it has" do
    cases = Enum.flat_map(domains(), &Isolation.cases/1)
    assert cases != []

    for {resource, kind} <- cases do
      assert {:recognised, _} = TenantIsolation.classify(resource)
      assert kind in [:read, :update, :destroy]
      assert Ash.Resource.Info.primary_action(resource, kind), "#{inspect(resource)} #{kind}"
    end
  end

  @tag subject: "Lagrange.Resource.TenantIsolation/no-case-names-resource-whose"
  test "no case names a resource whose policies ignore the tenant" do
    ignoring =
      for domain <- domains(),
          resource <- Ash.Domain.Info.resources(domain),
          TenantIsolation.classify(resource) == :none,
          do: resource

    assert ignoring != []
    cased = domains() |> Enum.flat_map(&Isolation.cases/1) |> Enum.map(&elem(&1, 0))
    assert MapSet.disjoint?(MapSet.new(ignoring), MapSet.new(cased))
  end

  @tag subject: "Lagrange.Resource/one-tenant-cannot-read-another"
  test "one tenant cannot read another's row" do
    assert Isolation.check(first_read_case(), Isolation.two_tenants(), []) == :isolated
  end

  @tag subject: "Lagrange.Resource/with-policies-skipped-same-check"
  test "with policies skipped the same check reports the leak" do
    assert {:leaked, _} =
             Isolation.check(first_read_case(), Isolation.two_tenants(), authorize?: false)
  end

  @tag subject: "Lagrange.Resource/exception-without-reason-is-refused"
  test "an exception without a reason is refused" do
    {resource, _} = first_read_case()

    error = assert_raise ArgumentError, fn -> Isolation.uncovered(domains(), [{resource, ""}]) end
    assert error.message =~ inspect(resource)
  end

  @tag subject: "Lagrange.Resource/every-tenant-scoped-resource-is"
  test "every tenant-scoped resource is covered or excepted" do
    assert Isolation.uncovered(domains(), Isolation.platform_exceptions()) == []
  end
end
