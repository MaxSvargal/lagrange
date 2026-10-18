# This file graded contract scenarios for `join-by-a-verified-email-domain`
# and stopped running the day that change was archived. Joining by a verified email domain are
# new in that change, so nothing else in the suite grades this behaviour.
# `Axonn.OpenspecCheck.ArchivedScenarios` holds the pair together.

defmodule Axonn.Accounts.JoinByDomainTest do
  @moduledoc """
  `accounts/FR-014` -- joining by a verified domain is the joiner's own act,
  needs a confirmed address, and does not re-admit somebody who was withdrawn.

  Every refusal is asserted beside a positive control: the same person and the
  same organization with only the one fact changed, being offered. A test that
  asserts only `[]` passes against an offer that never offers anything.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.Accounts
  alias Axonn.Accounts.DomainJoining
  alias Axonn.Accounts.User
  alias Axonn.Platform.TestSupport.Generators

  defp unique_domain, do: "j#{System.unique_integer([:positive])}.example.test"

  defp address(domain), do: "p#{System.unique_integer([:positive])}@#{domain}"

  # An active organization whose claim on `domain` is in the state asked for.
  defp organization(domain, opts \\ []) do
    tenant = Generators.Tenancy.active_tenant()
    {claimant, _} = Generators.Accounts.confirmed_user(email: address(domain))
    Generators.Accounts.membership(claimant, tenant)

    claim = Accounts.claim_email_domain!(tenant.id, domain, actor: claimant)

    claim =
      if Keyword.get(opts, :verified, true),
        do: Accounts.mark_email_domain_verified!(claim, authorize?: false),
        else: claim

    if Keyword.get(opts, :joining, true),
      do: Accounts.set_domain_joining!(claim, true, actor: claimant)

    tenant
  end

  defp colleague(domain) do
    {user, _password} = Generators.Accounts.confirmed_user(email: address(domain))
    user
  end

  defp offered_ids(user), do: user |> DomainJoining.offers_for() |> Enum.map(& &1.tenant_id)

  defp memberships(user),
    do: Accounts.memberships_for_user!(user.id, authorize?: false)

  describe "the colleague" do
    @tag subject: "Axonn.Accounts/offered-organization-one-act-makes"
    test "is offered the organization, and one act makes them a member of it" do
      domain = unique_domain()
      tenant = organization(domain)
      person = colleague(domain)

      assert [%{tenant_id: id, name: name}] = DomainJoining.offers_for(person)
      assert id == tenant.id
      assert name == tenant.name

      assert memberships(person) == []

      assert {:ok, _membership} = DomainJoining.join(person, tenant.id)
      assert [%{tenant_id: ^id}] = memberships(person)

      # Once in, it is not an offer.
      assert DomainJoining.offers_for(person) == []
    end

    @tag subject: "Axonn.Accounts/person-another-domain-offered-nothing"
    test "a person at another domain is offered nothing" do
      domain = unique_domain()
      _tenant = organization(domain)

      assert DomainJoining.offers_for(colleague("other-" <> domain)) == []
    end
  end

  describe "an unconfirmed address" do
    @tag subject: "Axonn.Accounts/offered-nothing-refused-join-however"
    test "is offered nothing and refused a join, however the person signed in" do
      domain = unique_domain()
      tenant = organization(domain)

      # The positive control: the same domain, confirmed.
      assert offered_ids(colleague(domain)) == [tenant.id]

      # Every strategy the resource declares reaches `offers_for/1` as a User,
      # and the only thing the rule reads is `confirmed_at`. What a strategy can
      # change is whether that field is set as a side effect -- the
      # `auto_confirm_actions` -- so the set of those is pinned: a new entry is
      # a new way to acquire a confirmed address and must be argued here.
      strategies =
        User |> AshAuthentication.Info.authentication_strategies() |> Enum.map(& &1.name)

      assert :password in strategies

      [confirmation] =
        User
        |> AshAuthentication.Info.authentication_add_ons()
        |> Enum.filter(&match?(%AshAuthentication.AddOn.Confirmation{}, &1))

      assert MapSet.subset?(
               MapSet.new(confirmation.auto_confirm_actions),
               MapSet.new([
                 :sign_in_with_magic_link,
                 :reset_password_with_token,
                 :establish_local_identity,
                 # An operator's studio account: its
                 # address is on the reserved `operators.invalid` domain, and
                 # `HouseAdmitsOperatorAccounts` refuses it at the domain
                 # claim and the domain join.
                 :provision_for_operator
               ])
             ),
             "a new auto-confirming action widens domain admission: " <>
               inspect(confirmation.auto_confirm_actions)

      for strategy <- strategies do
        {unconfirmed, _} = Generators.Accounts.user(email: address(domain))
        assert is_nil(unconfirmed.confirmed_at)

        assert DomainJoining.offers_for(unconfirmed) == [], "offered via #{strategy}"
        assert {:error, :not_offered} = DomainJoining.join(unconfirmed, tenant.id)
        assert memberships(unconfirmed) == []
      end
    end
  end

  describe "closed, unproved, or not enterable" do
    @tag subject: "Axonn.Accounts/proved-joining-off-offered-refuses"
    test "proved with joining off is not offered and refuses a join" do
      domain = unique_domain()
      tenant = organization(domain, joining: false)
      assert_refused(colleague(domain), tenant)
    end

    @tag subject: "Axonn.Accounts/joining-claim-unproved-offered-refuses"
    test "joining on with the claim unproved is not offered and refuses a join" do
      domain = unique_domain()
      tenant = organization(domain, verified: false)
      assert_refused(colleague(domain), tenant)
    end

    @tag subject: "Axonn.Accounts/suspended-organization-offered-refuses-join"
    test "a suspended organization is not offered and refuses a join" do
      domain = unique_domain()
      tenant = organization(domain)
      person = colleague(domain)
      assert offered_ids(person) == [tenant.id]

      Axonn.Tenancy.suspend_tenant!(tenant, "test", actor: Generators.Accounts.platform_admin())

      assert_refused(person, tenant)
    end

    @tag subject: "Axonn.Accounts/organization-claim-refuses-join-id"
    test "an organization with no claim at all refuses a join by id" do
      domain = unique_domain()
      _open = organization(domain)
      unclaimed = Generators.Tenancy.active_tenant()

      assert_refused(colleague(domain), unclaimed)
    end
  end

  describe "a withdrawn person" do
    @tag subject: "Axonn.Accounts/offered-organization-again-until-invitation"
    test "is not offered the organization again, until an invitation is accepted" do
      domain = unique_domain()
      tenant = organization(domain)
      person = colleague(domain)

      {:ok, membership} = DomainJoining.join(person, tenant.id)
      :ok = Accounts.withdraw_membership!(membership, authorize?: false)

      assert_refused(person, tenant)

      {inviter, _} = Generators.Accounts.confirmed_user(email: address(domain))
      Generators.Accounts.membership(inviter, tenant)
      invitation = Accounts.invite!(to_string(person.email), tenant.id, actor: inviter)
      {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: person)

      assert {:ok, nil} =
               Accounts.join_exclusion_for(person.id, tenant.id,
                 authorize?: false,
                 not_found_error?: false
               )

      # Accepting made them a member, which by itself hides the offer. Remove
      # the row by a route that records no exclusion, and the domain offers the
      # organization again.
      import Ecto.Query, only: [from: 2]
      {:ok, person_id} = Ecto.UUID.dump(person.id)
      {1, _} = Axonn.Platform.TestRepo.delete_all(from(m in "memberships", where: m.user_id == ^person_id))

      assert offered_ids(person) == [tenant.id]
    end

    @tag subject: "Axonn.Accounts/accept-fails-leaves-exclusion-standing"
    test "an accept that fails leaves the exclusion standing" do
      domain = unique_domain()
      tenant = organization(domain)
      person = colleague(domain)

      {:ok, membership} = DomainJoining.join(person, tenant.id)
      :ok = Accounts.withdraw_membership!(membership, authorize?: false)

      {inviter, _} = Generators.Accounts.confirmed_user(email: address(domain))
      Generators.Accounts.membership(inviter, tenant)
      invitation = Accounts.invite!(to_string(person.email), tenant.id, actor: inviter)

      # A hook registered after every change of the action runs after the
      # clear; its failure must roll the clear back with the grant.
      assert {:error, _rolled_back} =
               invitation
               |> Ash.Changeset.for_update(:accept, %{}, actor: person)
               |> Ash.Changeset.after_action(fn _changeset, _result ->
                 {:error, "accept failed late"}
               end)
               |> Ash.update()

      assert {:ok, _still} =
               Accounts.join_exclusion_for(person.id, tenant.id, authorize?: false)

      assert memberships(person) == []
    end

    @tag subject: "Axonn.Accounts/memory-audit-log"
    test "the memory is not the audit log" do
      domain = unique_domain()
      tenant = organization(domain)
      person = colleague(domain)

      {:ok, membership} = DomainJoining.join(person, tenant.id)
      :ok = Accounts.withdraw_membership!(membership, authorize?: false)

      # Every audit row, gone. The platform prunes none today; a prune is the
      # ordinary future of an unbounded log.
      Axonn.Platform.TestRepo.delete_all("identity_events")

      assert_refused(person, tenant)
    end
  end

  describe "signing in" do
    @tag subject: "Axonn.Accounts/grants-nothing-person-rule-admit"
    test "grants nothing to a person the rule would admit" do
      domain = unique_domain()
      tenant = organization(domain)
      {person, password} = Generators.Accounts.confirmed_user(email: address(domain))

      strategy = AshAuthentication.Info.strategy!(User, :password)

      assert {:ok, signed_in} =
               AshAuthentication.Strategy.action(strategy, :sign_in, %{
                 "email" => to_string(person.email),
                 "password" => password
               })

      assert signed_in.id == person.id
      assert memberships(person) == []
      assert offered_ids(signed_in) == [tenant.id]
    end
  end

  defp assert_refused(person, tenant) do
    refute tenant.id in offered_ids(person)
    assert {:error, :not_offered} = DomainJoining.join(person, tenant.id)
    refute Enum.any?(memberships(person), &(&1.tenant_id == tenant.id))
  end
end
