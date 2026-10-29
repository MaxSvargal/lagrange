defmodule Lagrange.Promoted.OrganizationNameScopeTest do
  @moduledoc """
  Promoted out of the archived change `smooth-the-path-from-sign-up-to-build`.

  `tenancy/FR-013`: an organization's name is unique to the account that
  founded it.
  """
  # Sync: node_global -- founds organizations by a name shared across accounts
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Accounts
  alias Lagrange.Accounts.OrganizationCreation
  alias Lagrange.Platform.TestSupport.Generators

  defp tenant_ids(user),
    do: user.id |> Accounts.memberships_for_user!(authorize?: false) |> Enum.map(& &1.tenant_id)

  describe "two accounts each found Default" do
    @tag subject: "Lagrange.Accounts.OrganizationCreation/both-succeed-each-member-of"
    test "both succeed, each a member of its own only" do
      {first, _} = Generators.Accounts.user()
      {second, _} = Generators.Accounts.user()

      assert {:ok, %{tenant: a, founded?: true}} = OrganizationCreation.create(first, "Default")
      assert {:ok, %{tenant: b, founded?: true}} = OrganizationCreation.create(second, "Default")

      assert a.id != b.id
      assert a.name == "Default" and b.name == "Default"
      assert tenant_ids(first) == [a.id]
      assert tenant_ids(second) == [b.id]
    end
  end

  describe "one account founds the same name twice" do
    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/second-submission-enters-first-organization"
    test "the second submission enters the first organization" do
      {user, _} = Generators.Accounts.user()

      assert {:ok, %{tenant: first, founded?: true}} =
               OrganizationCreation.create(user, "Default")

      assert {:ok, %{tenant: again, founded?: false}} =
               OrganizationCreation.create(user, "Default")

      assert again.id == first.id
      assert tenant_ids(user) == [first.id]
    end
  end

  describe "another account's name" do
    @tag subject: "Lagrange.Accounts.OrganizationCreation/founds-new-organization-and-grants"
    test "founds a new organization and grants nothing in the other" do
      name = "Acme #{System.unique_integer([:positive])}"
      {owner, _} = Generators.Accounts.user()
      {other, _} = Generators.Accounts.user()

      {:ok, %{tenant: owned}} = OrganizationCreation.create(owner, name)

      assert {:ok, %{tenant: created, founded?: true}} = OrganizationCreation.create(other, name)

      assert created.id != owned.id
      assert created.created_by_id == other.id
      refute owned.id in tenant_ids(other)
      assert tenant_ids(owner) == [owned.id]
    end
  end
end
