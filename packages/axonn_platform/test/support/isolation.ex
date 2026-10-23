defmodule Axonn.Platform.TestSupport.Isolation do
  @moduledoc """
  The package's side of `Axonn.Resource.Test.Isolation` (`platform/FR-006`,
  `platform/FR-007`): its tenants and the platform resources it excepts, each
  with a reason.
  """

  import Axonn.TestKit.Context, only: [scope_for: 2]
  @behaviour Axonn.Resource.Test.Isolation

  @impl true
  def scope do
    tenant = Axonn.Platform.TestSupport.Generators.Tenancy.active_tenant()
    actor = Axonn.Platform.TestSupport.Generators.Accounts.normal_actor()
    scope = scope_for(tenant, actor)
    scope
  end

  @impl true
  def exceptions do
    by_membership =
      "isolated by an organization-membership check on the actor, not a tenant column " <>
        "the kit can seed"

    [
      {Axonn.Accounts.User, by_membership},
      {Axonn.Accounts.Membership, by_membership},
      {Axonn.Accounts.Invitation, by_membership},
      {Axonn.Accounts.Event, by_membership},
      {Axonn.Tenancy.Tenant,
       "the row is the tenant: its read compares the row's own id with the scope's"}
    ]
  end
end
