defmodule Lagrange.Tenancy.MemberWriteGuardTest do
  @moduledoc """
  A member, in their own tenant's scope, is authorized for no write on the
  tenant row but `:rename` (`studio/FR-026`). Reads (`:read`, `:active`)
  are the read policy's business, graded in `Lagrange.Tenancy.PolicyTest`.

  A new action on `Tenant` lands here unauthorized for members, because the
  admin policy covers every write by type. If this fails, a policy was widened.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- a member is authorized for no write on their own tenant row

  alias Lagrange.Tenancy.Tenant
  alias Lagrange.Platform.TestSupport.Generators

  @tag subject: "Lagrange.Tenancy.Tenant/member-may-make-write-their"
  test "a member may make no write on their tenant but renaming it" do
    tenant = Generators.Tenancy.active_tenant()
    {user, _password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(user, tenant)
    opts = [context: %{tenant_id: tenant.id}, maybe_is: false]

    authorized =
      for action <- Ash.Resource.Info.actions(Tenant),
          action.type != :read,
          subject = if(action.type == :create, do: Tenant, else: tenant),
          Ash.can?({subject, action.name, %{}}, user, opts),
          do: action.name

    assert authorized == [:rename]
  end
end
