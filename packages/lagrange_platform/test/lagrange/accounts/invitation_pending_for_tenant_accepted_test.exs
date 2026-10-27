defmodule Lagrange.Accounts.InvitationPendingForTenantAcceptedTest do
  @moduledoc """
  Task 1.4, the half that needs a real organization — an accepted invitation is
  no longer outstanding (`accounts/FR-004`).

  `@moduletag :real_schemas` because accepting is refused unless the
  organization exists and is `active`
  (`Lagrange.Accounts.Invitation.Validations.Acceptable`), and a
  generated UUID is neither. Its sibling
  `Lagrange.Accounts.InvitationPendingForTenantTest` covers everything that does
  not need one, which is nine of the ten assertions.
  """
  # Sync: shared_sandbox -- the :real_schemas sweep truncates every public table.
  use Lagrange.Platform.DataCase, async: false

  @moduletag :real_schemas

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Platform.TestSupport.Generators

  @tag subject: "Lagrange.Accounts/accepted-invitation-drops-off-organization"
  test "an accepted invitation drops off the organization's outstanding list" do
    tenant = Generators.Tenancy.active_tenant()
    {alice, _} = Generators.Accounts.user()
    Generators.Accounts.membership(alice, tenant.id)

    invited = "accepter-#{System.unique_integer([:positive])}@example.test"
    invitation = Accounts.invite!(invited, tenant.id, actor: alice)

    assert {:ok, [%{id: id}]} = pending_for_tenant(tenant.id, alice)
    assert id == invitation.id

    {accepter, _} = Generators.Accounts.user(email: invited)
    Accounts.accept_invitation!(invitation, actor: accepter)

    assert {:ok, []} = pending_for_tenant(tenant.id, alice)
  end

  defp pending_for_tenant(tenant_id, actor) do
    Invitation
    |> Ash.Query.for_read(:pending_for_tenant, %{tenant_id: tenant_id}, actor: actor)
    |> Ash.read()
  end
end
