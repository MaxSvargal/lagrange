defmodule Axonn.Accounts.InvitationPendingForTenantAcceptedTest do
  @moduledoc """
  Task 1.4, the half that needs a real organization — an accepted invitation is
  no longer outstanding (`accounts/FR-004`).

  `@moduletag :committing` because accepting is refused unless the
  organization exists and is `active`
  (`Axonn.Accounts.Invitation.Validations.Acceptable`), and a
  generated UUID is neither. Its sibling
  `Axonn.Accounts.InvitationPendingForTenantTest` covers everything that does
  not need one, which is nine of the ten assertions.
  """
    use Axonn.Platform.DataCase, async: true

  @moduletag :committing

  alias Axonn.Accounts
  alias Axonn.Accounts.Invitation
  alias Axonn.Platform.TestSupport.Generators

  @tag subject: "Axonn.Accounts/accepted-invitation-drops-off-organization"
  test "an accepted invitation drops off the organization's outstanding list" do
    tenant = Generators.Tenancy.active_tenant()
    AxonnTestKit.Database.committing_tenant(Axonn.Platform.TestRepo, tenant.id)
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
