defmodule Lagrange.Accounts.InvitationPendingForTenantTest do
  @moduledoc """
  Task 1.4 — `accounts/FR-004`: an organization's outstanding invitations are
  visible to its members, and admitting them to that admitted nobody to
  anything else.

  The one case that is not here is accepting, which needs an organization that
  really exists and is really active — `Lagrange.Accounts.Invitation.Validations.Acceptable`
  asks the tenant its state. That is
  `Lagrange.Accounts.InvitationPendingForTenantAcceptedTest`, tagged
  `:real_schemas` for the one test rather than dragging these ten onto a
  provisioned schema.

  The pair of assertions matters more than either half. `Lagrange.Accounts.Invitation`'s
  read policy is what makes an invitation readable by the address it names and
  by the member who issued it; that is the accepting path, and it must still
  admit exactly those two. The new question — "what is outstanding for this
  organization" — is a separate action with its own bypass, because an
  invitation whose issuer has since left is otherwise visible to nobody.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    other_tenant_id = Ash.UUID.generate()

    {alice, _} = Generators.Accounts.user()
    {bob, _} = Generators.Accounts.user()
    {carol, _} = Generators.Accounts.user()

    Generators.Accounts.membership(alice, tenant_id)
    Generators.Accounts.membership(bob, tenant_id)
    Generators.Accounts.membership(carol, other_tenant_id)

    invited = "invited-#{System.unique_integer([:positive])}@example.test"
    invitation = Accounts.invite!(invited, tenant_id, actor: alice)

    %{
      tenant_id: tenant_id,
      other_tenant_id: other_tenant_id,
      alice: alice,
      bob: bob,
      carol: carol,
      invited: invited,
      invitation: invitation
    }
  end

  describe "accounts/FR-004/S1 — a member sees an invitation another member issued" do
    @tag criterion: "accounts/FR-004/S1"
    @tag subject: "Lagrange.Accounts/second-member-sees-though-they"
    test "the second member sees it, though they neither issued nor received it", ctx do
      assert {:ok, [%{id: id}]} = pending_for_tenant(ctx.tenant_id, ctx.bob)
      assert id == ctx.invitation.id
    end

    @tag subject: "Lagrange.Accounts/expired-invitation-longer-outstanding"
    test "an expired invitation is no longer outstanding", ctx do
      expired =
        Accounts.invite!(
          "expired-#{System.unique_integer([:positive])}@example.test",
          ctx.tenant_id,
          %{expires_at: DateTime.add(DateTime.utc_now(), -60, :second)},
          actor: ctx.alice
        )

      assert {:ok, outstanding} = pending_for_tenant(ctx.tenant_id, ctx.bob)
      refute expired.id in Enum.map(outstanding, & &1.id)
    end
  end

  describe "accounts/FR-004/S2 — outside the organization, nothing" do
    @tag criterion: "accounts/FR-004/S2"
    @tag subject: "Lagrange.Accounts/member-different-organization-told-nothing"
    test "a member of a different organization is told nothing", ctx do
      assert {:ok, []} = pending_for_tenant(ctx.tenant_id, ctx.carol)
    end

    @tag criterion: "accounts/FR-004/S2"
    @tag subject: "Lagrange.Accounts/invited-address-disclosed-outsider"
    test "the invited address is not disclosed to an outsider", ctx do
      {:ok, outstanding} = pending_for_tenant(ctx.tenant_id, ctx.carol)

      refute ctx.invited in Enum.map(outstanding, &to_string(&1.email))
    end

    @tag subject: "Lagrange.Accounts/actorless-read-refused"
    test "an actorless read is refused", ctx do
      assert {:error, %Ash.Error.Forbidden{}} = pending_for_tenant(ctx.tenant_id, nil)
    end
  end

  describe "the accepting path's reads admit exactly whom they did" do
    @tag subject: "Lagrange.Accounts/invited-address-still-reads-invitation"
    test "the invited address still reads the invitation by id", ctx do
      {invitee, _} = Generators.Accounts.user(email: ctx.invited)

      assert {:ok, %{id: id}} = Accounts.get_invitation(ctx.invitation.id, actor: invitee)
      assert id == ctx.invitation.id
    end

    @tag subject: "Lagrange.Accounts/issuer-still-reads-invitation-id"
    test "the issuer still reads the invitation by id", ctx do
      assert {:ok, %{id: id}} = Accounts.get_invitation(ctx.invitation.id, actor: ctx.alice)
      assert id == ctx.invitation.id
    end

    @tag criterion: "accounts/FR-004/S2"
    @tag subject: "Lagrange.Accounts/fellow-member-still-read-through"
    test "a fellow member still cannot read it through the general read", ctx do
      # Bob is admitted to `pending_for_tenant` and to nothing else. If this
      # starts succeeding, the bypass has escaped its action.
      assert {:error, %Ash.Error.Invalid{errors: [%Ash.Error.Query.NotFound{}]}} =
               Accounts.get_invitation(ctx.invitation.id, actor: ctx.bob)
    end

    @tag subject: "Lagrange.Accounts/pending-email-still-answers-address"
    test "pending_for_email still answers for the address and for nobody else", ctx do
      {invitee, _} = Generators.Accounts.user(email: ctx.invited)

      assert {:ok, [%{id: id}]} =
               Accounts.pending_invitations_for(ctx.invited, actor: invitee)

      assert id == ctx.invitation.id
      assert {:ok, []} = Accounts.pending_invitations_for(ctx.invited, actor: ctx.bob)
    end
  end

  defp pending_for_tenant(tenant_id, actor) do
    Invitation
    |> Ash.Query.for_read(:pending_for_tenant, %{tenant_id: tenant_id}, actor: actor)
    |> Ash.read()
  end
end
