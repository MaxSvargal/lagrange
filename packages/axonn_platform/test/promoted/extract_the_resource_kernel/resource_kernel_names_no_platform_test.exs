defmodule Axonn.Promoted.ExtractTheResourceKernel.ResourceKernelNamesNoPlatformTest do
  @moduledoc """
  Promoted out of the archived change extract-the-resource-kernel.

  `platform/FR-004/S2` -- an adopting resource gets the configured bypass and audit change.
  `platform/FR-004/S3` -- only an active tenant gets a scope.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.Scope
  alias Axonn.Tenancy
  alias Axonn.Platform.TestSupport.Generators

  @tag subject: "Axonn.Accounts.Invitation/adopting-resource-carries-configured-operator"
  test "an adopting resource carries the configured operator check and audit change" do
    config = Application.fetch_env!(:axonn_resource, :operator_access)
    resource = Axonn.Accounts.Invitation

    checks =
      for policy <- Ash.Policy.Info.policies(resource),
          check <- List.wrap(policy.condition) ++ Enum.map(policy.policies, & &1.check),
          do: check

    assert Enum.any?(checks, &match?({Axonn.Resource.Checks.ActorIsOperator, _}, &1))
    assert Axonn.Resource.operator_access(:operator_check) == config[:operator_check]

    audit = Axonn.Resource.Changes.Audit
    assert Axonn.Resource.operator_access(:audit_change) == config[:audit_change]

    assert Enum.any?(Ash.Resource.Info.changes(resource), fn change ->
             match?({^audit, _}, change.change) and
               Enum.sort(change.on) == [:create, :destroy, :update]
           end)
  end

  @tag subject: "Axonn.Tenancy/suspended-tenant-gets-no-scope"
  test "a suspended tenant gets no scope and an active one does" do
    admin = Generators.Accounts.platform_admin()

    active = Generators.Tenancy.active_tenant()
    assert {:ok, scope} = Scope.for_tenant(active)
    assert Scope.tenant_id(scope) == active.id

    {:ok, suspended} =
      Tenancy.suspend_tenant(Generators.Tenancy.active_tenant(), "non-payment", actor: admin)

    assert {:error, :tenant_suspended} = Scope.for_tenant(suspended)
  end
end
