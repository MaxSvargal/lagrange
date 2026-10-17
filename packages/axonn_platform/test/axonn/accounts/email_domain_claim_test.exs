# This file graded contract scenarios for `join-by-a-verified-email-domain`
# and stopped running the day that change was archived. Email domain claims are
# new in that change, so nothing else in the suite grades this behaviour.
# `Axonn.OpenspecCheck.ArchivedScenarios` holds the pair together.

defmodule Axonn.Accounts.EmailDomainClaimTest do
  @moduledoc """
  `accounts/FR-013` -- an organization claims an email domain, proves it by
  publishing its own token at `_axonn-join.<domain>`, and the proof decides
  nothing about who is admitted.

  DNS is `Axonn.TestSupport.CannedResolver`, the routing change's seam. Every
  test uses a domain nothing else uses, so canned answers cannot leak between
  tests.
  """
  use Axonn.Platform.DataCase, async: true
  use ExUnitProperties
  import Axonn.Platform.TestSupport.Helpers, only: [reload: 1]

  alias Axonn.Accounts
  alias Axonn.Accounts.DomainJoining
  alias Axonn.Accounts.EmailDomainClaim
  alias Axonn.Accounts.VerifyEmailDomain
  alias Axonn.TestSupport.CannedResolver
  alias Axonn.TestSupport.Generators
  alias Axonn.Routing.Verification
  alias Axonn.Studio.VerifyDomain
  alias Axonn.TestSupport.VerifyDomainChecks

  defp unique_domain, do: "d#{System.unique_integer([:positive])}.example.test"

  defp member(tenant, domain) do
    {user, _password} =
      Generators.Accounts.confirmed_user(
        email: "m#{System.unique_integer([:positive])}@#{domain}"
      )

    Generators.Accounts.membership(user, tenant)
    user
  end

  defp claim!(tenant, user, domain),
    do: Accounts.claim_email_domain!(tenant.id, domain, actor: user)

  defp sweep, do: VerifyDomainChecks.check()

  describe "a fresh claim" do
    test "is unverified, admits nobody, and holds a token of its own" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()
      claimant = member(tenant, domain)

      claim = claim!(tenant, claimant, domain)

      assert is_nil(claim.verified_at)
      assert claim.joining_enabled == false
      assert to_string(claim.domain) == domain
      assert claim.claimed_by_id == claimant.id

      # 256 bits, url-safe, and derived from neither the domain nor the
      # organization.
      assert claim.verification_token =~ ~r/\A[A-Za-z0-9_-]{43}\z/
      refute claim.verification_token =~ domain
      refute claim.verification_token =~ tenant.id

      # Another organization claiming the same domain gets another token.
      other = Generators.Tenancy.active_tenant()
      second = claim!(other, member(other, domain), domain)
      refute second.verification_token == claim.verification_token

      # And somebody at the domain, in no organization, is offered nothing.
      {colleague, _} =
        Generators.Accounts.confirmed_user(
          email: "c#{System.unique_integer([:positive])}@#{domain}"
        )

      assert DomainJoining.offers_for(colleague) == []
    end
  end

  describe "per-organization uniqueness" do
    property "two organizations may hold a domain; one may not hold it twice" do
      check all(
              repeats <-
                StreamData.list_of(StreamData.integer(0..2), min_length: 1, max_length: 4),
              max_runs: 10
            ) do
        domain = unique_domain()

        tenants =
          for times <- repeats do
            tenant = Generators.Tenancy.active_tenant()
            user = member(tenant, domain)

            results =
              for _ <- 0..times do
                Accounts.claim_email_domain(tenant.id, domain, actor: user)
              end

            assert match?([{:ok, _} | _], results)
            assert Enum.all?(tl(results), &match?({:error, _}, &1))
            tenant
          end

        for tenant <- tenants do
          assert [_one] = Accounts.email_domain_claims_in!(tenant.id, authorize?: false)
        end
      end
    end
  end

  describe "the proof" do
    test "the claim's own token at its label verifies it, and turns nothing on" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()
      claim = claim!(tenant, member(tenant, domain), domain)

      CannedResolver.txt(EmailDomainClaim.join_name(domain), [
        "v=spf1 -all",
        claim.verification_token
      ])

      assert :ok = sweep()

      proved = reload(claim)
      assert %DateTime{} = proved.verified_at
      assert proved.joining_enabled == false
    end
  end

  describe "what does not prove a claim" do
    test "another claim's token at the label does not verify it" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()
      claim = claim!(tenant, member(tenant, domain), domain)

      other = Generators.Tenancy.active_tenant()
      foreign = claim!(other, member(other, domain), domain)

      CannedResolver.txt(EmailDomainClaim.join_name(domain), [foreign.verification_token])

      assert {:error, {:txt_mismatch, published: 1}} =
               VerifyEmailDomain.verify(claim, &CannedResolver.txt/1)

      :ok = sweep()
      assert is_nil(reload(claim).verified_at)
    end

    test "the claim's own token at the hostname challenge label does not verify it" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()
      claim = claim!(tenant, member(tenant, domain), domain)

      refute EmailDomainClaim.join_label() == "_axonn-challenge"

      # One zone, answering at both labels: the right token at the wrong label,
      # nothing but another value at the right one.
      CannedResolver.txt(Axonn.Routing.Verify.challenge_name(domain), [claim.verification_token])
      CannedResolver.txt(EmailDomainClaim.join_name(domain), ["unrelated"])

      :ok = sweep()
      assert is_nil(reload(claim).verified_at)
    end
  end

  describe "whose domain it is" do
    test "a member at another domain is refused, and the refusal names the domain" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()
      outsider = member(tenant, "other-" <> domain)

      assert {:error, %Ash.Error.Invalid{} = error} =
               Accounts.claim_email_domain(tenant.id, domain, actor: outsider)

      assert Enum.any?(error.errors, &(&1.field == :domain and &1.message =~ domain))
      assert Accounts.email_domain_claims_in!(tenant.id, authorize?: false) == []
    end

    test "a shared suffix or a shared first label is not the same domain" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()
      [first | _] = String.split(domain, ".")

      for address_domain <- ["evil-" <> domain, "sub." <> domain, first <> ".example.org"] do
        user = member(tenant, address_domain)

        assert {:error, _refused} = Accounts.claim_email_domain(tenant.id, domain, actor: user),
               "a member at #{address_domain} claimed #{domain}"
      end
    end

    test "an unconfirmed address may not claim even its own domain" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()

      {user, _} =
        Generators.Accounts.user(email: "u#{System.unique_integer([:positive])}@#{domain}")

      Generators.Accounts.membership(user, tenant)

      assert {:error, _refused} = Accounts.claim_email_domain(tenant.id, domain, actor: user)
    end

    test "the domain is compared as typed, not as cased or punctuated" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()
      user = member(tenant, domain)

      claim = claim!(tenant, user, " @" <> String.upcase(domain) <> ". ")
      assert to_string(claim.domain) == domain
    end
  end

  describe "the verification window" do
    test "an expired claim is removed and the domain is claimable again; a verified one stays" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()
      user = member(tenant, domain)
      stale = claim!(tenant, user, domain)

      proved_domain = unique_domain()
      proved_tenant = Generators.Tenancy.active_tenant()

      proved =
        proved_tenant
        |> claim!(member(proved_tenant, proved_domain), proved_domain)
        |> Accounts.mark_email_domain_verified!(authorize?: false)

      assert :ok = VerifyDomainChecks.tick(60_000)

      fresh_domain = unique_domain()
      fresh = claim!(tenant, member(tenant, fresh_domain), fresh_domain)

      assert :ok = VerifyDomainChecks.tick(VerifyDomain.window_ms() - 60_000)

      assert {:error, _gone} = Ash.get(EmailDomainClaim, stale.id, authorize?: false)
      assert reload(proved).verified_at
      assert reload(fresh)

      assert {:ok, _again} = Accounts.claim_email_domain(tenant.id, domain, actor: user)
    end
  end

  describe "a resolver that errors" do
    test "leaves every claim exactly as it was, over repeated passes" do
      domain = unique_domain()
      tenant = Generators.Tenancy.active_tenant()
      claim = claim!(tenant, member(tenant, domain), domain)
      before = reload(claim)

      CannedResolver.fail_txt(EmailDomainClaim.join_name(domain), :servfail)

      for _pass <- 1..3, do: assert(:ok = sweep())

      assert reload(claim) == before

      assert {:error, {:txt_lookup_failed, :servfail}} =
               Verification.attempt(before)
    end
  end
end
