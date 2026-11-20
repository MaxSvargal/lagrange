defmodule Lagrange.Platform.TestSupport.Isolation do
  @moduledoc """
  The package's side of `Lagrange.Resource.Test.Isolation` (`platform/FR-006`,
  `platform/FR-007`): its tenants and the platform resources it excepts, each
  with a reason.
  """

  import Lagrange.TestKit.Context, only: [scope_for: 2]
  @behaviour Lagrange.Resource.Test.Isolation

  # The actor is a registered person, so a row the kit seeds for a resource
  # that belongs to a person is the actor's own and its read can find it.
  @impl true
  def scope do
    tenant = Lagrange.Platform.TestSupport.Generators.Tenancy.active_tenant()
    {actor, _password} = Lagrange.Platform.TestSupport.Generators.Accounts.user()
    scope_for(tenant, actor)
  end

  @impl true
  def exceptions do
    by_membership =
      "isolated by an organization-membership check on the actor, not a tenant column " <>
        "the kit can seed"

    [
      {Lagrange.Accounts.User, by_membership},
      {Lagrange.Accounts.Membership, by_membership},
      {Lagrange.Accounts.Invitation, by_membership},
      {Lagrange.Accounts.Event, by_membership},
      {Lagrange.Accounts.BoundSession,
       "a member reads only their own session unless the access model lets them manage " <>
         "sessions, and the kit's actor owns no seeded row; its cases run without the " <>
         "policy in Lagrange.Accounts.BoundSessionsTest"},
      {Lagrange.Tenancy.Tenant,
       "the row is the tenant: its read compares the row's own id with the scope's"}
    ]
  end
end
