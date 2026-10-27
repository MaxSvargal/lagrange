defmodule Lagrange.Accounts.BindingTest do
  @moduledoc "Which organization a session defaults to, and what membership does not do (accounts/FR-051, accounts/FR-054)."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts.Binding
  alias Lagrange.Platform.TestSupport.Generators

  describe "the default organization" do
    @tag scenario: "accounts/FR-051/S1"
    test "a single membership binds without asking" do
      {user, _password} = Generators.Accounts.user()
      tenant = Generators.Tenancy.active_tenant()
      Generators.Accounts.membership(user, tenant)

      assert {:ok, tenant_id} = Binding.resolve_default(user)
      assert tenant_id == tenant.id
    end

    @tag scenario: "accounts/FR-051/S3"
    test "several memberships leave the choice to the person" do
      {user, _password} = Generators.Accounts.user()
      Generators.Accounts.membership(user, Generators.Tenancy.active_tenant())
      Generators.Accounts.membership(user, Generators.Tenancy.active_tenant())

      assert {:error, :organization_not_chosen} = Binding.resolve_default(user)
    end
  end

  describe "what membership decides" do
    @tag scenario: "accounts/FR-054/S1"
    test "identity resources are not tenant-scoped" do
      for resource <- [Lagrange.Accounts.User, Lagrange.Accounts.Membership] do
        assert Ash.Resource.Info.multitenancy_strategy(resource) == nil,
               "#{inspect(resource)} is tenant-scoped"
      end
    end
  end
end
