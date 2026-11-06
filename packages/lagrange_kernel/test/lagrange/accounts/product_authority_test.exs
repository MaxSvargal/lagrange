defmodule Lagrange.Accounts.ProductAuthorityTest do
  @moduledoc """
  The platform's member actions ask the product's authority
  (`accounts/FR-056`), which fails closed (`accounts/FR-057`).
  """
  # protects: a product's refusal of a member action, and the platform's own refusal of a stranger
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  require Ash.Query

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Accounts.Membership
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    tenant = Generators.Tenancy.active_tenant()
    other = Generators.Tenancy.active_tenant()
    {member, _} = Generators.Accounts.user()
    {allowed, _} = Generators.Accounts.user()
    {colleague, _} = Generators.Accounts.user()
    {stranger, _} = Generators.Accounts.user()

    Generators.Accounts.membership(member, tenant)
    Generators.Accounts.membership(allowed, tenant)
    colleague_grant = Generators.Accounts.membership(colleague, tenant)
    Generators.Accounts.membership(stranger, other)

    %{
      tenant: tenant,
      member: member,
      allowed: allowed,
      colleague: colleague,
      colleague_grant: colleague_grant,
      stranger: stranger
    }
  end

  defp address, do: "invitee-#{System.unique_integer([:positive])}@example.test"

  defp invitations_to(email) do
    Invitation
    |> Ash.Query.filter(email == ^email)
    |> Ash.read!(authorize?: false)
  end

  defp invite(email, tenant, actor) do
    Invitation
    |> Ash.Changeset.for_create(:invite, %{email: email, tenant_id: tenant.id}, actor: actor)
    |> Ash.create()
  end

  defp granted?(grant) do
    Membership |> Ash.Query.filter(id == ^grant.id) |> Ash.exists?(authorize?: false)
  end

  defp withdraw(grant, actor),
    do: grant |> Ash.reload!(authorize?: false) |> Ash.destroy(action: :withdraw, actor: actor)

  @tag criterion: "accounts/FR-056/S1"
  @tag scenario: "accounts/FR-056/S1"
  test "a member the product refuses cannot invite, and an allowed member can", ctx do
    Authority.answer(ctx.member, :invite, false)
    email = address()

    assert {:error, %Ash.Error.Forbidden{}} = invite(email, ctx.tenant, ctx.member)
    assert [] = invitations_to(email)

    assert {:ok, %Invitation{}} = invite(email, ctx.tenant, ctx.allowed)
    assert [_one] = invitations_to(email)
    assert {ctx.tenant.id, :invite, Invitation} in Authority.calls(ctx.allowed)
  end

  @tag criterion: "accounts/FR-056/S1"
  @tag scenario: "accounts/FR-056/S1"
  @tag subject: "accounts/FR-056/S1/another-organization-refused-before-authority"
  test "a person of another organization is refused before the authority is asked", ctx do
    email = address()

    assert {:error, %Ash.Error.Forbidden{}} = invite(email, ctx.tenant, ctx.stranger)
    assert {:error, %Ash.Error.Forbidden{}} = withdraw(ctx.colleague_grant, ctx.stranger)
    assert [] = invitations_to(email)
    assert granted?(ctx.colleague_grant)
    assert [] = Authority.calls(ctx.stranger)
  end

  @tag criterion: "accounts/FR-056/S2"
  @tag scenario: "accounts/FR-056/S2"
  test "with no authority named, any member invites", ctx do
    with_config(:lagrange_kernel, product: Lagrange.Platform.Test.FixtureProduct)
    Authority.answer(ctx.member, :invite, false)
    email = address()

    assert {:ok, %Invitation{}} = invite(email, ctx.tenant, ctx.member)
    assert [] = Authority.calls(ctx.member)
  end

  @tag criterion: "accounts/FR-056/S3"
  @tag scenario: "accounts/FR-056/S3"
  test "a member refused every withdrawal still leaves, and cannot withdraw another", ctx do
    Authority.answer(ctx.member, :withdraw, false)
    own = Accounts.membership_for!(ctx.member.id, ctx.tenant.id, authorize?: false)

    assert {:error, %Ash.Error.Forbidden{}} = withdraw(ctx.colleague_grant, ctx.member)
    assert granted?(ctx.colleague_grant)

    assert :ok = withdraw(own, ctx.member)
    refute granted?(own)
    assert [{_, :withdraw, %Membership{id: id}}] = Authority.calls(ctx.member)
    assert id == ctx.colleague_grant.id
  end

  @tag criterion: "accounts/FR-057/S1"
  @tag scenario: "accounts/FR-057/S1"
  test "a raising authority refuses the withdrawal and the log names it", ctx do
    Authority.answer(ctx.member, :withdraw, :raise)

    log =
      capture_log(fn ->
        assert {:error, %Ash.Error.Forbidden{} = error} =
                 withdraw(ctx.colleague_grant, ctx.member)

        refute Exception.message(error) =~ "test authority"
      end)

    assert granted?(ctx.colleague_grant)
    assert log =~ ":withdraw"
    assert log =~ ctx.tenant.id
  end

  @tag criterion: "accounts/FR-057/S1"
  @tag subject: "accounts/FR-057/S1/exit-answer-other-than-true-each-refuse"
  test "an exit and an answer other than true each refuse", ctx do
    for answer <- [:exit, :yes, nil] do
      Authority.answer(ctx.member, :invite, answer)

      log =
        capture_log(fn ->
          assert {:error, %Ash.Error.Forbidden{}} = invite(address(), ctx.tenant, ctx.member)
        end)

      assert log =~ ":invite", "#{inspect(answer)} was not logged"
      :ets.delete(Authority, {:answer, ctx.member.id, :invite})
    end
  end

  describe "every member action asks the authority (accounts/FR-056/S1)" do
    setup ctx do
      domain = "d#{System.unique_integer([:positive])}.example.test"

      {manager, _} =
        Generators.Accounts.confirmed_user(
          email: "m#{System.unique_integer([:positive])}@#{domain}"
        )

      {refused, _} =
        Generators.Accounts.confirmed_user(
          email: "r#{System.unique_integer([:positive])}@#{domain}"
        )

      Generators.Accounts.membership(manager, ctx.tenant)
      Generators.Accounts.membership(refused, ctx.tenant)

      claimed = "c#{System.unique_integer([:positive])}.example.test"
      {claimant, _} = Generators.Accounts.confirmed_user(email: "c@#{claimed}")
      Generators.Accounts.membership(claimant, ctx.tenant)
      claim = Accounts.claim_email_domain!(ctx.tenant.id, claimed, actor: claimant)
      {:ok, pending} = invite(address(), ctx.tenant, manager)

      Map.merge(ctx, %{
        domain: domain,
        manager: manager,
        refused: refused,
        claim: claim,
        pending: pending
      })
    end

    defp rows({:ok, rows}), do: rows
    defp rows({:error, %Ash.Error.Forbidden{}}), do: []

    defp ids(result), do: result |> rows() |> Enum.map(& &1.id)

    # Each row: the action, what it does for `actor`, and whether the
    # organization-wide answer came back.
    defp reach(ctx) do
      [
        {:pending_for_tenant,
         fn actor ->
           ctx.pending.id in ids(Accounts.outstanding_invitations_in(ctx.tenant.id, actor: actor))
         end},
        {:roster_for_tenant,
         fn actor ->
           ctx.colleague_grant.id in ids(
             Accounts.organization_roster(ctx.tenant.id, actor: actor)
           )
         end},
        {:for_tenant,
         fn actor ->
           ctx.claim.id in ids(Accounts.email_domain_claims_in(ctx.tenant.id, actor: actor)) or
             Accounts.events_in(ctx.tenant.id, actor: actor) |> rows() |> Enum.any?()
         end},
        {:for_shared_organization,
         fn actor ->
           ctx.colleague.id in ids(Accounts.organization_members(ctx.tenant.id, actor: actor))
         end},
        {:claim,
         fn actor ->
           match?(
             {:ok, _},
             Accounts.claim_email_domain(ctx.tenant.id, "#{ctx.domain}", actor: actor)
           )
         end},
        {:set_joining,
         fn actor ->
           match?({:ok, _}, Accounts.set_domain_joining(ctx.claim, true, actor: actor))
         end},
        {:release,
         fn actor -> :ok == Accounts.release_email_domain_claim(ctx.claim, actor: actor) end}
      ]
    end

    @tag criterion: "accounts/FR-056/S1"
    @tag subject: "accounts/FR-056/S1/refused-member-not-admitted"
    test "a member the authority refuses is not admitted to the organization's side", ctx do
      for {action, admitted?} <- reach(ctx) do
        Authority.answer(ctx.refused, action, false)
        refute admitted?.(ctx.refused), "#{inspect(action)} admitted a refused member"
      end
    end

    @tag criterion: "accounts/FR-056/S1"
    @tag subject: "accounts/FR-056/S1/another-organization-never-admitted"
    test "a person of another organization is not admitted, whatever the authority says", ctx do
      for {action, admitted?} <- reach(ctx) do
        refute admitted?.(ctx.stranger), "#{inspect(action)} admitted a stranger"
      end

      assert [] = Authority.calls(ctx.stranger)
    end

    @tag criterion: "accounts/FR-056/S1"
    @tag subject: "accounts/FR-056/S1/member-authority-allows-admitted-each"
    test "a member the authority allows is admitted to each", ctx do
      for {action, admitted?} <- reach(ctx) do
        assert admitted?.(ctx.manager), "#{inspect(action)} refused an allowed member"
      end
    end
  end
end
