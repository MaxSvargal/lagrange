defmodule Lagrange.Accounts.ProductAuthorityGrantTest do
  @moduledoc """
  The product is told of each grant inside the grant's transaction
  (`accounts/FR-058`).
  """
  # protects: no membership exists without the row the product wrote for it
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Accounts
  alias Lagrange.Accounts.DomainJoining
  alias Lagrange.Accounts.Membership
  alias Lagrange.Accounts.OrganizationCreation
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)
    :ok
  end

  defp memberships(user) do
    Membership |> Ash.Query.filter(user_id == ^user.id) |> Ash.read!(authorize?: false)
  end

  # Read past the note's tenancy: a failed creation leaves no tenant to scope by.
  defp roles(user) do
    from(note in "tenant_notes",
      where: like(note.body, ^"%:#{user.id}"),
      select: {type(note.tenant_id, Ecto.UUID), note.body}
    )
    |> Repo.all()
  end

  defp organization_name, do: "authority-#{System.unique_integer([:positive])}"

  @tag criterion: "accounts/FR-058/S1"
  @tag scenario: "accounts/FR-058/S1"
  test "the creator's role is written with the organization, and neither when it fails" do
    {founder, _} = Generators.Accounts.user()
    Authority.on_grant(founder, :owner)

    assert {:ok, %{tenant: tenant}} = OrganizationCreation.create(founder, organization_name())
    assert [%{tenant_id: id}] = memberships(founder)
    assert id == tenant.id
    assert [{^id, "creation:" <> _}] = roles(founder)

    {failing, _} = Generators.Accounts.user()
    Authority.on_grant(failing, :fail)

    assert {:error, _} = OrganizationCreation.create(failing, organization_name())
    assert [] = memberships(failing)
    assert [] = roles(failing)
  end

  @tag criterion: "accounts/FR-058/S1"
  @tag subject: "accounts/FR-058/S1/invitation-and-domain-join-tell-how-granted"
  test "an accepted invitation and a domain join tell the authority how they granted" do
    tenant = Generators.Tenancy.active_tenant()
    {inviter, _} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)
    {invitee, _} = Generators.Accounts.confirmed_user()
    Authority.on_grant(invitee, :owner)

    invitation = Accounts.invite!(invitee.email, tenant.id, actor: inviter)
    assert {:ok, _} = Accounts.accept_invitation(invitation, actor: invitee)
    assert [{_, "invitation:" <> _}] = roles(invitee)

    {joinable, joiner} = Generators.Accounts.domain_offer()
    Authority.on_grant(joiner, :fail)

    assert {:error, _} = DomainJoining.join(joiner, joinable.id)
    assert [] = memberships(joiner)
    assert [] = roles(joiner)

    Authority.on_grant(joiner, :owner)
    assert {:ok, _} = DomainJoining.join(joiner, joinable.id)
    assert [{_, "domain:" <> _}] = roles(joiner)
  end
end
