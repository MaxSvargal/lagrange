defmodule Lagrange.Accounts.OrganizationCreationTest do
  @moduledoc """
  Self-serve organization creation (017 `FR-045`, `FR-047`–`FR-049`, `FR-052`,
  `FR-054`).

  ## The oracle is a pair of rows, not a return value

  `FR-045` is a claim about what is **in the database afterwards**: an
  organization row, a membership row, and a link between them. The assertions
  re-read both from `Lagrange.Platform.TestRepo` through their own resources rather than
  inspecting the map `create/2` returned, so a function that builds a plausible
  struct and writes nothing fails here.

  ## Why the races need no `:real_schemas`

  Inside the sandbox the racing tasks share one connection, which serialises
  them but does not spare them the `unique_name` index: the second `INSERT`
  still violates it, so the loser's path is walked and asserted on.
  mutant: `arbitrated/3` answers `fail(:provision_failed, ...)` instead of
  observing the winner -> red on the same-account race.

  Names are unique per founder (`tenancy/FR-013`): another account's name is
  never in the way, so a stranger founds their own and enters nothing.

  `tenant_schema_count/0` reads `pg_namespace`, which an open transaction does
  not hide, so it needs no tag either.
  """
  # Sync: node_global -- attaches telemetry handlers that see every process's organization events.
  use Lagrange.Platform.DataCase, async: false
  import Lagrange.Platform.TestSupport.Helpers, only: [stored_tenant: 1]

  require Ash.Query

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Membership
  alias Lagrange.Accounts.OrganizationCreation
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Tenancy.Tenant
  alias Lagrange.Tenancy.Telemetry, as: TenancyTelemetry

  defp unique_name(prefix), do: "#{prefix}-#{System.unique_integer([:positive])}"

  defp stored_membership(user_id, tenant_id) do
    Membership
    |> Ash.Query.filter(user_id == ^user_id and tenant_id == ^tenant_id)
    |> Ash.read_one!(authorize?: false)
  end

  describe "creating an organization (FR-045)" do
    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/writes-both-rows-linked-account",
           "tenancy/FR-024/S1"
         ]
    test "writes both rows, linked, and the account is a member of what it made" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("acme")

      assert {:ok, %{tenant: tenant, membership: membership}} =
               OrganizationCreation.create(user, name)

      stored_tenant = stored_tenant(tenant.id)
      stored_membership = stored_membership(user.id, tenant.id)

      refute is_nil(stored_tenant), "no organization row exists for the id that was returned"
      refute is_nil(stored_membership), "no membership row links this account to it"

      assert stored_tenant.name == name
      assert stored_membership.id == membership.id

      # The link, asserted in the direction that matters: the membership names
      # the organization that was created, not some other one.
      assert stored_membership.tenant_id == stored_tenant.id
      assert stored_membership.user_id == user.id
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/organization-active-reachable-rather-merely"
    test "the organization is active, so it is reachable rather than merely present" do
      {user, _password} = Generators.Accounts.user()

      assert {:ok, %{tenant: tenant}} = OrganizationCreation.create(user, unique_name("live"))

      assert stored_tenant(tenant.id).state == :active,
             """
             The organization was created but never activated.

             `Lagrange.Scope` refuses to build a scope for anything but an `active`
             tenant, so a `:provisioning` organization is one the creator cannot
             enter -- which is `FR-045`'s "unreachable by anyone" arriving by a
             different route than the one the ordering guards against.
             """
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/creator-bind-session-creating"
    test "the creator can bind a session to it, which is what creating it was for" do
      {user, _password} = Generators.Accounts.user()

      assert {:ok, %{tenant: tenant}} = OrganizationCreation.create(user, unique_name("bindable"))

      # `Binding.bind/2` is the production path `/organizations` uses. Asserting
      # through it rather than re-checking the membership row is the difference
      # between "the rows exist" and "the product works".
      assert {:ok, scope} = Lagrange.Accounts.Binding.bind(user, tenant.id)
      assert Lagrange.Scope.tenant_id(scope) == tenant.id
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/unauthenticated-caller-creates-nothing"
    test "an unauthenticated caller creates nothing" do
      before = organization_count()

      assert {:error, error} = OrganizationCreation.create(nil, unique_name("ghost"))
      assert OrganizationCreation.refusal(error) == :not_authenticated
      assert organization_count() == before
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/blank-name-refused-creates-nothing"
    test "a blank name is refused and creates nothing" do
      {user, _password} = Generators.Accounts.user()
      before = organization_count()

      for blank <- ["", "   ", nil] do
        assert {:error, error} = OrganizationCreation.create(user, blank)
        assert OrganizationCreation.refusal(error) == :name_required
      end

      assert organization_count() == before
    end
  end

  describe "a name already in use - the security bound on observing it" do
    @tag subject: "Lagrange.Accounts.OrganizationCreation/stranger-founds-their-let-somebody"
    test "a stranger founds their own and is not let into somebody else's organization" do
      {owner, _password} = Generators.Accounts.user()
      {stranger, _password} = Generators.Accounts.user()
      name = unique_name("contested")

      assert {:ok, %{tenant: tenant}} = OrganizationCreation.create(owner, name)

      assert {:ok, %{tenant: own, founded?: true}} = OrganizationCreation.create(stranger, name)
      refute own.id == tenant.id

      assert is_nil(stored_membership(stranger.id, tenant.id)),
             "A stranger who typed an organization's name became a member of it."
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/refusal-organization-being-torn-down"
    test "a refusal into an organization being torn down costs the caller nothing" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("being-torn-down")

      # The owner's own row, finished, with no membership on it -- the crash
      # `FR-045`'s ordering is designed to survive -- which has since been
      # offboarded. Re-submitting the name reaches the repair branch of
      # `observe/2` and is refused there, because the organization is on its way
      # out and cannot be activated.
      {:ok, tenant} =
        Lagrange.Tenancy.provision_tenant(name, %{created_by_id: user.id}, authorize?: false)

      {:ok, tenant} = Lagrange.Tenancy.activate_tenant(tenant, authorize?: false)
      {:ok, tenant} = Lagrange.Tenancy.offboard_tenant(tenant, authorize?: false)

      assert is_nil(stored_membership(user.id, tenant.id)),
             "this test's premise is wrong: the account is already a member"

      assert {:error, error} = OrganizationCreation.create(user, name)
      assert OrganizationCreation.refusal(error) == :tenant_offboarding

      # ⚠️ **The half this is really about.** `adopt/3` asks about the state
      # before it grants; granting first commits a membership into an
      # organization being torn down and then returns the refusal.
      assert is_nil(stored_membership(user.id, tenant.id)),
             """
             A refused creation committed a membership anyway.

             A refusal must cost the caller nothing, which means the state that
             is going to refuse has to be asked before the grant and not after
             it.
             """
    end
  end

  # ---------------------------------------------------------------------------
  # FR-047 is three properties, not one
  # ---------------------------------------------------------------------------
  #
  # The requirement reads: "Two accounts creating organizations concurrently
  # MUST both succeed with distinct organizations, and one account submitting
  # creation twice MUST NOT produce two." Those are two claims, and the
  # same-name race is a third that neither states but `002`:125 does. One test
  # trying to be all three is a test that cannot fail informatively, so there
  # are three below and each says which property it is.

  describe "property 1 - concurrent, distinct (FR-047, first half)" do
    @tag timeout: 120_000
    @tag subject: "Lagrange.Accounts.OrganizationCreation/three-accounts-racing-three-names"
    test "three accounts racing with three names all succeed, in their own organizations" do
      accounts =
        for _each <- 1..3, do: {elem(Generators.Accounts.user(), 0), unique_name("distinct")}

      # `Task.async_stream` runs each body in its own process. Under the
      # ordinary sandbox those processes share the owner's one connection, so
      # they are serialised rather than simultaneous -- and the assertions below
      # hold either way, which the moduledoc measures. Same idiom as
      # `Lagrange.Tenancy.ProvisioningTest`, which races the layer underneath this
      # one.
      results =
        accounts
        |> Task.async_stream(
          fn {user, name} -> {user, OrganizationCreation.create(user, name)} end,
          timeout: :infinity,
          max_concurrency: 3
        )
        |> Enum.map(fn {:ok, result} -> result end)

      created =
        for {user, result} <- results do
          assert {:ok, %{tenant: tenant}} = result,
                 "a concurrent creation of a uniquely-named organization failed: #{inspect(result)}"

          {user, tenant}
        end

      tenant_ids = for {_user, tenant} <- created, do: tenant.id

      assert tenant_ids |> Enum.uniq() |> length() == 3,
             "the three races collapsed onto fewer organizations"

      # ── Each account is in its own, and in nobody else's ────────────────────
      #
      # Two oracles, and they are not redundant:
      #
      #   * the **authorized** read goes through `Lagrange.Accounts.Membership`'s
      #     read policy as each account, so it says what that account can see;
      #   * the **bypassed** read after it says what exists, which the first
      #     cannot: a bug that granted everyone everything and also leaked
      #     through the policy is invisible to a policy-only check.
      #
      # Counting alone proves neither: a shared-state bug would still produce
      # three tenants and three memberships.
      for {user, tenant} <- created do
        {:ok, visible} = Accounts.memberships_for_user(user.id, actor: user)

        assert Enum.map(visible, & &1.tenant_id) == [tenant.id],
               """
               Asking as #{user.id}, the organizations this account can see are
               not exactly the one it created.

               This is the authorized read: `Lagrange.Accounts.Membership`'s read
               policy filters to `user_id == ^actor(:id)`. A result with more
               than one entry means a concurrent creation granted this account
               membership of an organization it did not create.
               """

        for {_other_user, other_tenant} <- created, other_tenant.id != tenant.id do
          assert is_nil(stored_membership(user.id, other_tenant.id)),
                 """
                 An account created one organization and ended up in another.

                 Read with `authorize?: false` on purpose: the question here is
                 whether the row exists at all, which a policy-filtered read
                 would answer `nil` to either way.
                 """
        end
      end
    end
  end

  describe "property 2 - one account, submitted twice (FR-047, second half)" do
    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/second-submission-returns-first-organization",
           "tenancy/FR-025/S1"
         ]
    test "the second submission returns the first organization rather than a second one" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("double-submit")

      assert {:ok, %{tenant: first}} = OrganizationCreation.create(user, name)
      assert {:ok, %{tenant: second}} = OrganizationCreation.create(user, name)

      # Idempotence, not refusal. A person who submits the form twice has not
      # made a mistake, and `Lagrange.Accounts.Membership`'s `:grant` upserts, so
      # the second pass through is the same grant rather than a duplicate-key
      # error surfaced as an apology.
      assert first.id == second.id, "a second submission produced a second organization"
      assert organization_count(name) == 1
      assert membership_count(user.id) == 1
    end
  end

  describe "property 3 - the same-name race (002:125, and FR-045 under a lost race)" do
    @tag timeout: 120_000
    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/one-organization-results-caller-told",
           "tenancy/FR-025/S2"
         ]
    test "one organization results, every caller is told the truth, and nothing partial survives" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("stampede")

      schemas_before = tenant_schema_count()

      results =
        1..5
        |> Task.async_stream(
          fn _each -> OrganizationCreation.create(user, name) end,
          timeout: :infinity,
          max_concurrency: 5
        )
        |> Enum.map(fn {:ok, result} -> result end)

      successes = for {:ok, created} <- results, do: created
      refusals = for {:error, error} <- results, do: OrganizationCreation.refusal(error)

      assert successes != [],
             "none of five same-name submissions succeeded: #{inspect(results)}"

      assert successes |> Enum.map(& &1.tenant.id) |> Enum.uniq() |> length() == 1,
             """
             The successful submissions did not all return the same organization.

             returned: #{inspect(successes |> Enum.map(& &1.tenant.id) |> Enum.uniq())}
             """

      # `FR-048`, the counting half, under a stampede. Exactly one of five
      # concurrent submissions may report having founded anything, because
      # exactly one row was created.
      assert Enum.count(successes, & &1.founded?) == 1,
             """
             #{Enum.count(successes, & &1.founded?)} of the concurrent submissions
             reported founding an organization. One organization was created, so
             one of them is entitled to say so.
             """

      # ── What the losers are told ────────────────────────────────────────────
      #
      # Every loser here is the same account that won in another task, so
      # `:name_taken` would be false: `Lagrange.Tenancy.Tenant.created_by_id` is
      # written in the same `INSERT` that claims the name, and a loser
      # recognises its own work as soon as the row is visible.
      # `:organization_provisioning` is the one legitimate refusal: a loser
      # arriving between `provision` and `activate` cannot adopt it yet.
      #
      # ⚠️ Account for every submission: `refusals` is legitimately empty when
      # every loser arrives after the grant commits, and `Enum.all?/2` over
      # `[]` is `true`.
      assert length(successes) + length(refusals) == 5,
             """
             Five submissions produced #{length(successes)} successes and
             #{length(refusals)} refusals, which do not account for all five.

             Something came back that is neither, and this test's other
             assertions are all about the two.
             """

      # Partitioning all five does not force `refusals` to be non-empty
      # (`successes = 5, refusals = 0` satisfies the sum), so each outcome is
      # asserted individually: a success that re-entered the one organization,
      # or a refusal that gave the one legitimate reason.
      for {outcome, index} <- Enum.with_index(results, 1) do
        case outcome do
          {:ok, created} ->
            assert created.tenant.name == name,
                   "submission #{index} succeeded into an organization with another name"

          {:error, error} ->
            assert OrganizationCreation.refusal(error) == :organization_provisioning,
                   """
                   Submission #{index} of a same-name race with itself was refused for a
                   reason other than `:organization_provisioning`:
                   #{inspect(OrganizationCreation.refusal(error))}

                   `:name_taken` here in particular is a lie -- the name is taken by
                   this very account, in the tab it just submitted from.
                   """
        end
      end

      # Every non-founding success is a real re-entry into the one organization,
      # not a second creation wearing `founded?: false`.
      for success <- successes do
        assert success.tenant.name == name
        refute is_nil(stored_membership(user.id, success.tenant.id))
      end

      # ── No partial state ────────────────────────────────────────────────────
      #
      # The valuable half, and the half a return value cannot show. `FR-045`
      # forbids a memberless organization, and a lost race is exactly where one
      # would come from.

      assert organization_count(name) == 1
      assert membership_count(user.id) == 1

      for tenant <- tenants_named(name) do
        refute is_nil(stored_membership(user.id, tenant.id)),
               """
               An organization named #{inspect(name)} exists with nobody in it.

               `FR-045`: an organization that exists with no members is
               unreachable by anyone and must not be a state this system can
               produce. A losing racer that inserted a tenant row and then failed
               before granting is how one appears.
               """
      end

      assert tenant_schema_count() == schemas_before,
             """
             Five same-name submissions created #{tenant_schema_count() - schemas_before} tenant schemas.

             ⚠️ This assertion used to permit exactly one, because provisioning
             issued `CREATE SCHEMA` and a loser could get that far before losing.
             `tenancy/FR-001/S1`: provisioning creates no schema, so the count
             may not move for a winner either.
             """
    end
  end

  defp founded_id({:ok, created}), do: [created.tenant.id]
  defp founded_id({:error, _refused}), do: []

  describe "racing for one name - the security bound still holds" do
    @tag timeout: 120_000
    @tag subject: "Lagrange.Accounts.OrganizationCreation/one-account-racing-itself-founds"
    test "one account racing itself founds one organization" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("double-click")

      results =
        1..3
        |> Task.async_stream(fn _ -> OrganizationCreation.create(user, name) end,
          timeout: :infinity,
          max_concurrency: 3
        )
        |> Enum.map(fn {:ok, result} -> result end)

      # A loser arriving between `provision` and `activate` cannot adopt the row yet and is
      # refused `:organization_provisioning`, the one legitimate refusal (see the five-way race
      # above); a slow database makes that likely. Nothing else may come back.
      for {:error, error} <- results do
        assert OrganizationCreation.refusal(error) == :organization_provisioning
      end

      assert [_one] = results |> Enum.flat_map(&founded_id/1) |> Enum.uniq()
      assert organization_count(name) == 1
    end

    @tag timeout: 120_000
    @tag subject: "Lagrange.Accounts.OrganizationCreation/strangers-racing-one-name-found"
    test "strangers racing for one name each found their own and enter nothing else" do
      accounts = for _each <- 1..3, do: elem(Generators.Accounts.user(), 0)
      name = unique_name("contested-race")

      results =
        accounts
        |> Task.async_stream(
          fn user -> {user, OrganizationCreation.create(user, name)} end,
          timeout: :infinity,
          max_concurrency: 3
        )
        |> Enum.map(fn {:ok, result} -> result end)

      successes = for {user, {:ok, created}} <- results, do: {user, created.tenant}

      assert length(successes) == 3,
             "a stranger was refused a name only another account holds: #{inspect(results)}"

      assert organization_count(name) == 3

      for {user, tenant} <- successes, {other, _} <- successes, other.id != user.id do
        assert is_nil(stored_membership(other.id, tenant.id)),
               "a racing stranger was made a member of another account's organization"
      end
    end
  end

  # ---------------------------------------------------------------------------
  # FR-049. Creation is bounded
  # ---------------------------------------------------------------------------

  describe "the bound on how many one account may create (FR-049)" do
    @tag timeout: 180_000
    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/account-refused-past-bound-nothing",
           "tenancy/FR-027/S1"
         ]
    test "the account is refused past the bound, and nothing is created by the refusal" do
      {user, _password} = Generators.Accounts.user()
      bound = OrganizationCreation.organizations_per_account()

      # Real creations, not fabricated rows: the bound counts what provisioning
      # produced, and a test that inserted `tenants` rows by hand would pass
      # against an implementation that never wrote `created_by_id` at all.
      for index <- 1..bound do
        assert {:ok, _created} =
                 OrganizationCreation.create(user, unique_name("bounded-#{index}")),
               "creation #{index} of #{bound} failed, so the bound was never reached"
      end

      before = organization_count()
      schemas_before = tenant_schema_count()

      assert {:error, error} = OrganizationCreation.create(user, unique_name("over-the-bound"))
      assert OrganizationCreation.refusal(error) == :organization_limit_reached

      # ⚠️ The half that matters: a "refusal" that still provisioned would
      # report the right thing to the caller and cost exactly what it always did.
      assert organization_count() == before, "a refused creation created a tenant row"

      assert tenant_schema_count() == schemas_before,
             """
             A refused creation created a PostgreSQL schema.

             ⚠️ The schema used to be the expensive half -- raw DDL plus a full
             tenant migration run -- and this asserted that a bound refusing
             after provisioning is not a bound at all. Since `tenancy/FR-001`
             nothing creates one, so what this holds now is `FR-001/S1` from a
             second direction: not even the refused path can.
             """
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/account-bound-still-re-submit"
    test "an account at the bound can still re-submit a name it already owns" do
      {user, _password} = Generators.Accounts.user()
      bound = OrganizationCreation.organizations_per_account()
      names = for index <- 1..bound, do: unique_name("at-bound-#{index}")

      for name <- names do
        assert {:ok, _created} = OrganizationCreation.create(user, name)
      end

      # ⚠️ The name is resolved before the bound is asked: re-entering an
      # existing organization founds nothing, so a double-click on the form for
      # an account's fifth organization is not a 429.
      assert {:ok, %{founded?: false, tenant: tenant}} =
               OrganizationCreation.create(user, List.last(names)),
             "an account at the bound was refused its own existing organization"

      assert tenant.name == List.last(names)
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/account-bound-still-reclaim-name"
    test "an account at the bound can still reclaim a name its own failure stranded" do
      {user, _password} = Generators.Accounts.user()
      bound = OrganizationCreation.organizations_per_account()

      # Every one of this account's organizations is wreckage: the state
      # `FR-049`'s amendment calls "worse than no bound", an account at the
      # bound with **zero usable organizations** and its dead names held
      # against everybody by `unique_name`.
      names = for index <- 1..bound, do: unique_name("all-stranded-#{index}")
      for name <- names, do: strand(user, name)

      assert {:ok, %{tenant: tenant, founded?: true}} =
               OrganizationCreation.create(user, hd(names)),
             """
             An account whose every creation had failed could not create
             anything, including a replacement for one of its own failures.

             The bound must not be able to lock an account out of recovering
             from our failure.
             """

      assert stored_tenant(tenant.id).state == :active
      refute is_nil(stored_membership(user.id, tenant.id))
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/wreckage-occupy-slot"
    test "wreckage does not occupy a slot" do
      {user, _password} = Generators.Accounts.user()
      bound = OrganizationCreation.organizations_per_account()

      for index <- 1..bound, do: strand(user, unique_name("dead-#{index}"))

      # A different name entirely, so this is not the reclaim path. `FR-049`'s
      # amendment asks which states occupy a slot and why;
      # `Lagrange.Accounts.OrganizationCreation`'s moduledoc answers, and this is
      # the half of that answer a user would feel.
      assert {:ok, _created} = OrganizationCreation.create(user, unique_name("first-real-one")),
             """
             An account was refused its first working organization because five
             of our failed provisions were counted against its allowance.
             """
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/bound-holds-provisioning-action-itself",
           "tenancy/FR-027/S2"
         ]
    test "the bound holds on the provisioning action itself, not only on this module" do
      {user, _password} = Generators.Accounts.user()
      bound = OrganizationCreation.organizations_per_account()

      # ⚠️ **`FR-049`'s third amendment, stated as a test.** The bound lives on
      # the creating action, not on today's caller, so this test goes around
      # `create/2` and provisions through the resource.
      for index <- 1..bound do
        assert {:ok, _tenant} =
                 Lagrange.Tenancy.provision_tenant(
                   unique_name("direct-#{index}"),
                   %{created_by_id: user.id},
                   authorize?: false
                 )
      end

      before = organization_count()
      schemas_before = tenant_schema_count()

      assert {:error, error} =
               Lagrange.Tenancy.provision_tenant(
                 unique_name("direct-over-the-bound"),
                 %{created_by_id: user.id},
                 authorize?: false
               ),
             """
             A caller that provisions through the resource rather than through
             `Lagrange.Accounts.OrganizationCreation` is not bounded.

             `FR-049`: "A path that inserts a row without evaluating the bound
             violates this requirement no matter how the path is justified."
             `:provision` is the only action that inserts a tenant row, so the
             bound has to be on it -- otherwise every future founding path is a
             new opportunity to forget.
             """

      # ⚠️ **Which refusal, not merely that there was one.** Any `{:error, _}`
      # passes the assertion above, including one for an unrelated reason with
      # the bound deleted from the action.
      #
      # The bound's own sentence, on the bound's own field. Not
      # `OrganizationCreation.refusal/1`: that reads the vocabulary of the
      # creation *path*, and this call deliberately goes around the path to
      # reach the resource.
      assert bound_refusal?(error),
             """
             The direct provision was refused, but not by the founding bound.

             error: #{inspect(error)}
             """

      assert organization_count() == before, "a refused provision created a tenant row"
      assert tenant_schema_count() == schemas_before, "a refused provision created a schema"
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/operator-provision-charged-anybody-allowance"
    test "an operator provision is not charged to anybody's allowance" do
      # `created_by_id` is `nil` for every operator path. There is no account to
      # bound, and a bound that refused operator provisioning would be a
      # self-serve product decision reaching into the control plane.
      for _index <- 1..(OrganizationCreation.organizations_per_account() + 2) do
        assert {:ok, _tenant} =
                 Lagrange.Tenancy.provision_tenant(unique_name("operator"), %{},
                   authorize?: false
                 )
      end
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/being-invited-organizations-consume-bound",
           "tenancy/FR-027/S3"
         ]
    test "being invited into organizations does not consume the bound" do
      {founder, _password} = Generators.Accounts.user()
      {guest, _password} = Generators.Accounts.user()

      assert {:ok, %{tenant: tenant}} = OrganizationCreation.create(founder, unique_name("host"))

      # Membership without founding. `FR-049` bounds *founding*, and counting
      # memberships instead would refuse this account an organization of its own
      # for a cost somebody else paid -- and would state a reason untrue of it.
      Accounts.grant_membership!(guest.id, tenant.id, authorize?: false)

      assert {:ok, _created} = OrganizationCreation.create(guest, unique_name("guests-own")),
             """
             An account that had been invited into an organization was refused
             one of its own.

             The bound must count organizations this account founded, not
             organizations it belongs to.
             """
    end
  end

  # ---------------------------------------------------------------------------
  # FR-052. A failed provision must not poison the name
  # ---------------------------------------------------------------------------

  describe "wreckage left by a creation that died partway (FR-052)" do
    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/name-comes-free-account-stranded",
           "tenancy/FR-028/S1"
         ]
    test "the name comes free, for the account that stranded it" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("stranded")

      stranded = strand(user, name)

      # ⚠️ Otherwise the account is told the name is taken, by an organization
      # that does not work and nobody owns: `unique_name` is a real index and
      # the row is permanent.
      assert {:ok, %{tenant: tenant}} = OrganizationCreation.create(user, name)

      refute tenant.id == stranded.id, "the stranded row was reused rather than replaced"
      assert stored_tenant(tenant.id).state == :active
      refute is_nil(stored_membership(user.id, tenant.id))

      assert is_nil(stored_tenant(stranded.id)),
             "the stranded row survived, so the name is still held by two organizations"

      assert organization_count(name) == 1
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/name-comes-free-anybody-stranger"
    test "the name comes free for anybody, but a stranger does not destroy it to get there" do
      {creator, _password} = Generators.Accounts.user()
      {somebody_else, _password} = Generators.Accounts.user()
      name = unique_name("abandoned")

      wreck = strand(creator, name)

      # ⚠️ A stranger never reclaims another account's row by typing its name:
      # a slow provision past the grace window is indistinguishable
      # from a dead one, so *"cross-account destruction must be removed"*.
      #
      #   > it does not require that the next person to type that name is the
      #   > one who cleans it up […] a name held until a platform-owned sweep
      #   > clears it is a delay.
      #
      # Names are unique per founder, so the stranger founds their own at
      # once and the wreck is left for the platform sweep.
      assert {:ok, %{tenant: own}} = OrganizationCreation.create(somebody_else, name)
      refute own.id == wreck.id

      refute is_nil(stored_tenant(wreck.id)),
             "a stranger's submission destroyed another account's tenant row"

      # And the promise that refusal makes is kept by the platform, not by the
      # next person to type the name.
      #
      # ⚠️ Without a sweep that clears the row, `:name_recovering` is a lie and
      # the name is held forever.
      sweep()

      assert is_nil(stored_tenant(wreck.id)),
             "the platform sweep did not clear the stranded row"

      assert {:ok, %{tenant: tenant}} = OrganizationCreation.create(somebody_else, name)
      assert tenant.id == own.id
      refute is_nil(stored_membership(somebody_else.id, tenant.id))
      assert organization_count(name) == 1
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/live-provision-mistaken-wreckage",
           "tenancy/FR-028/S2"
         ]
    test "a live provision is not mistaken for wreckage" do
      {user, _password} = Generators.Accounts.user()
      {stranger, _password} = Generators.Accounts.user()
      name = unique_name("in-flight")

      # Same shape as wreckage in every respect except age: `:provisioning`, no
      # schema, no members. The grace period is the only thing separating them,
      # and this is the test that stops it being removed as an inconvenience --
      # without it, one account typing a name would delete another account's
      # organization out from under it while its migrations ran.
      {:ok, in_flight} = fabricate_provisioning(user, name, age_seconds: 0)

      assert {:ok, %{tenant: own}} = OrganizationCreation.create(stranger, name)
      refute own.id == in_flight.id

      refute is_nil(stored_tenant(in_flight.id)),
             "a provision that had only just started was destroyed by a stranger typing its name"
    end

    @tag criterion: "tenancy/FR-001/S1"
    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/provisioning-row-nobody-provisioning-wreckage"
    test "a provisioning row nobody is provisioning is wreckage, and it is only a row" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("half-built")

      # **The main case.** What a dead provision leaves is a `:provisioning`
      # row and nothing else, and resubmitting the name
      # replaces it.
      schemas_before = tenant_schema_count()
      wreck = half_provisioned(user, name)

      assert tenant_schema_count() == schemas_before,
             "provisioning created a schema"

      assert {:ok, %{tenant: tenant}} = OrganizationCreation.create(user, name)

      refute tenant.id == wreck.id, "the half-built organization was reused rather than replaced"
      assert stored_tenant(tenant.id).state == :active

      assert is_nil(stored_tenant(wreck.id)),
             "the half-built row survived and still holds the name"

      # And the repair created no schema either.
      assert tenant_schema_count() == schemas_before,
             "the repair path created a tenant schema"
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/owner-provision-still-running-wreckage"
    test "an owner's own provision that is still running is not wreckage, however long it takes" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("slow-but-alive")

      # ⚠️ **The half of `FR-052` that ownership does not fix.** The row's own
      # account can reach the destroy, and resubmitting while its first
      # provision still runs would, on the age rule alone, destroy live work.
      #
      # This is a still-running provision after the grace window:
      # `:provisioning`, aged past it, memberless, holding a live claim. The
      # claim is the **only** thing distinguishing it from the wreckage test
      # above, which is why it is not optional bookkeeping.
      wreck_shaped = half_provisioned(user, name)
      still_running = claim(wreck_shaped)

      assert {:error, error} = OrganizationCreation.create(user, name)

      assert OrganizationCreation.refusal(error) == :organization_provisioning,
             """
             An account was allowed to reclaim its own organization while that
             organization was still being provisioned.

             `FR-052`: "Stranded MUST be decidable from recorded state, not
             inferred from elapsed time alone." The row records that something
             is provisioning it; the answer must come from that record and not
             from the clock.
             """

      refute is_nil(stored_tenant(still_running.id)),
             "a live provision's row was destroyed by its own account re-submitting the name"

      # And the platform sweep leaves it alone for the same reason, which is the
      # other place the destroy is reachable from.
      assert :ok = Lagrange.Tenancy.Workers.TenancyReconciler.perform(%Oban.Job{args: %{}})

      refute is_nil(stored_tenant(still_running.id)),
             "the reconciliation sweep discarded a provision that is still running"
    end

    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/provision-returned-known-dead-immediately"
    test "a provision that returned is known dead immediately, not after a second timeout" do
      {user, _password} = Generators.Accounts.user()

      # The mirror of the test above, and the reason the claim is *released*
      # rather than left to expire: a provisioning call that has returned has,
      # by definition, nothing running behind it. Waiting a further quarter of
      # an hour to admit that would be the fixed-timeout guess again.
      wreck = half_provisioned(user, unique_name("returned-and-dead"))

      assert is_nil(stored_tenant(wreck.id).provision_claim_expires_at),
             """
             A provisioning call returned and left its claim standing.

             `Lagrange.Tenancy.Changes.HoldProvisionClaim` clears the claim in an
             `after_transaction` hook precisely so that "the call returned" and
             "nothing is running" are the same fact.
             """

      assert Lagrange.Tenancy.Stranded.abandoned_provision?(stored_tenant(wreck.id))
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/half-provisioned-organization-never-activated",
           "tenancy/FR-024/S2"
         ]
    test "a half-provisioned organization is never activated and served from" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("never-promoted")

      # Inside the grace window, so it is not yet reclaimable, and not to be
      # activated either.
      #
      # ⚠️ Promoting a half-built provision to `:active` serves an application
      # from a database missing tables, and does it silently.
      wreck = half_provisioned(user, name, age_seconds: 0)

      assert {:error, error} = OrganizationCreation.create(user, name)
      assert OrganizationCreation.refusal(error) == :organization_provisioning

      assert stored_tenant(wreck.id).state == :provisioning,
             """
             A tenant whose migrations may never have finished was activated.

             There is no inspection that separates a complete schema from a
             half-built one, so nothing in `:provisioning` may be adopted.
             """
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/reconciliation-see-wreckage-other-half"
    test "reconciliation can see the wreckage, which is the other half of FR-052" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("visible-wreck")

      stranded = strand(user, name)

      {:ok, stranded_rows} = Lagrange.Tenancy.stranded_tenants(authorize?: false)

      assert stranded.id in Enum.map(stranded_rows, & &1.id),
             """
             A tenant row a dead provision left behind was invisible to
             reconciliation. Unrecoverable AND invisible is the pair `FR-052`
             exists to break.
             """
    end

    @tag criterion: "tenancy/FR-002/S1"
    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/reconciliation-names-condition-tests-proxy",
           "tenancy/FR-028/S3"
         ]
    test "reconciliation names the condition it tests, not a proxy for it" do
      {user, _password} = Generators.Accounts.user()
      wreck = half_provisioned(user, unique_name("visible-half"))

      {:ok, stranded_rows} = Lagrange.Tenancy.stranded_tenants()

      assert wreck.id in Enum.map(stranded_rows, & &1.id),
             """
             A row whose provisioning never finished was invisible to
             reconciliation.

             `FR-052` amended: detection must name the condition it tests --
             provisioning did not finish -- rather than the proxy "the schema is
             absent", which covered only failures before `CREATE SCHEMA`. Since
             `tenancy/FR-001` there is no schema to proxy through at all, so the
             recorded state is the only thing left to read.
             """
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/reconciliation-reads-row-ones-scope"
    test "reconciliation reads every row, not the ones a scope may see" do
      {user, _password} = Generators.Accounts.user()
      wreck = strand(user, unique_name("no-actor"))

      # ⚠️ No actor, no `authorize?: false`. Read through `Lagrange.Tenancy.Tenant`'s
      # policy (`id == ^context(:tenant_id)`), a sweep returns `{:ok, []}`
      # forever -- indistinguishable from a clean system.
      assert {:ok, rows} = Lagrange.Tenancy.stranded_tenants()

      assert wreck.id in Enum.map(rows, & &1.id),
             "reconciliation called the way a worker calls it could not see the wreckage"
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/sweep-runs-timer-one-reports"
    test "the sweep that runs on a timer is the one that reports it" do
      {user, _password} = Generators.Accounts.user()
      wreck = strand(user, unique_name("swept"))

      handler = "tenancy-reconcile-#{System.unique_integer([:positive])}"
      test = self()

      :ok =
        :telemetry.attach_many(
          handler,
          TenancyTelemetry.events(),
          fn event, measurements, metadata, _config ->
            send(test, {:telemetry, event, measurements, metadata})
          end,
          nil
        )

      on_exit(fn -> :telemetry.detach(handler) end)

      # ⚠️ What this asserts is that a caller **exists**: a reporting function
      # nobody calls satisfies the sentence of `FR-052` and not the requirement.
      #
      # `perform/1` directly, as every other sweep here is tested. The schedule
      # is in `config/config.exs`; this is the code it names.
      assert :ok = Lagrange.Tenancy.Workers.TenancyReconciler.perform(%Oban.Job{args: %{}})

      assert_receive {:telemetry, [:lagrange, :tenancy, :tenant_stranded], _measurements,
                      %{tenant_id: reported, conditions: conditions}}
                     when reported == wreck.id

      assert :provisioning_did_not_finish in conditions

      assert_receive {:telemetry, [:lagrange, :tenancy, :reconciled], %{stranded_tenants: count},
                      _md}

      assert count >= 1,
             """
             The per-sweep event reported nothing while the per-row event
             reported a row.

             Without a per-sweep count, "nothing is wrong" and "the sweep has
             not run since March" produce identical telemetry.
             """
    end
  end

  # ---------------------------------------------------------------------------
  # FR-055. The destroy is constrained by the action, not by its callers
  # ---------------------------------------------------------------------------

  describe "discarding a stranded organization (FR-055)" do
    @tag subject: "Lagrange.Accounts.OrganizationCreation/refuses-tenant-still-inside-grace"
    test "refuses a tenant that is still inside the grace window" do
      {user, _password} = Generators.Accounts.user()
      {:ok, in_flight} = fabricate_provisioning(user, unique_name("too-soon"), age_seconds: 0)

      assert {:error, _error} =
               Lagrange.Tenancy.discard_stranded_tenant(in_flight, actor: user, authorize?: false)

      refute is_nil(stored_tenant(in_flight.id)),
             "a provision that had only just started was destroyed"
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/refuses-tenant-provisioning"
    test "refuses a tenant that is not provisioning" do
      {user, _password} = Generators.Accounts.user()
      assert {:ok, %{tenant: live}} = OrganizationCreation.create(user, unique_name("alive"))

      # ⚠️ An `:active` organization with members in it, handed straight to the
      # destroy. The action itself refuses it; a docstring telling callers they
      # are responsible is what `FR-055` means by advisory.
      assert {:error, _error} =
               Lagrange.Tenancy.discard_stranded_tenant(live, actor: user, authorize?: false)

      assert stored_tenant(live.id).state == :active
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/refuses-stranded-tenant-somebody-member"
    test "refuses a stranded tenant that somebody is a member of" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("occupied-wreck")

      stranded = strand(user, name)
      Accounts.grant_membership!(user.id, stranded.id, authorize?: false)

      assert {:error, _error} =
               Lagrange.Tenancy.discard_stranded_tenant(stranded, actor: user, authorize?: false)

      refute is_nil(stored_tenant(stranded.id))
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/refuses-nobody-attribute-destruction"
    test "refuses when there is nobody to attribute the destruction to" do
      {user, _password} = Generators.Accounts.user()
      stranded = strand(user, unique_name("anonymous-discard"))

      # It could destroy another account's row and nothing anywhere
      # recorded who did it, because nothing was ever asked for.
      assert {:error, _error} =
               Lagrange.Tenancy.discard_stranded_tenant(stranded, authorize?: false)

      refute is_nil(stored_tenant(stranded.id))
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/refuses-another-account-s-discard",
           "tenancy/FR-030/S1"
         ]
    test "refuses an actor from another account" do
      {user, _password} = Generators.Accounts.user()
      {stranger, _password} = Generators.Accounts.user()
      stranded = strand(user, unique_name("not-yours"))

      # mutant: drop the actor check from `IsStranded` -> red on this test.
      assert {:error, _error} =
               Lagrange.Tenancy.discard_stranded_tenant(stranded,
                 actor: stranger,
                 authorize?: false
               )

      refute is_nil(stored_tenant(stranded.id)),
             "another account's actor destroyed a stranded organization it did not create"
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/records-caused-go-through",
           "tenancy/FR-030/S2"
         ]
    test "records who caused it when it does go through" do
      {user, _password} = Generators.Accounts.user()
      stranded = strand(user, unique_name("attributed"))

      handler = "discard-attribution-#{System.unique_integer([:positive])}"
      test = self()

      [event] =
        Enum.filter(Lagrange.Tenancy.Telemetry.events(), &(List.last(&1) == :transitioned))

      :ok =
        :telemetry.attach(
          handler,
          event,
          fn _event, _measurements, metadata, _config ->
            send(test, {:lifecycle, metadata})
          end,
          nil
        )

      on_exit(fn -> :telemetry.detach(handler) end)

      assert :ok =
               Lagrange.Tenancy.discard_stranded_tenant(stranded, actor: user, authorize?: false)

      assert_receive {:lifecycle, %{event: :discarded, actor_id: actor_id}}

      assert actor_id == user.id, "a discard was recorded with no account attached to it"
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/platform-sweep-discards-any-account-s"
    test "the platform sweep discards any account's stranded row" do
      {user, _password} = Generators.Accounts.user()
      stranded = strand(user, unique_name("swept"))

      assert :ok =
               Lagrange.Tenancy.discard_stranded_tenant(stranded,
                 actor: %{id: :tenancy_reconciler, platform_admin?: true},
                 authorize?: false
               )

      assert is_nil(stored_tenant(stranded.id))
    end
  end

  # ---------------------------------------------------------------------------
  # FR-054. What a name may be
  # ---------------------------------------------------------------------------

  describe "the bound on a name (FR-054)" do
    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/name-past-length-bound-refused",
           "tenancy/FR-029/S1"
         ]
    test "a name past the length bound is refused and stores nothing" do
      {user, _password} = Generators.Accounts.user()
      before = organization_count()

      # Unbounded, 100,000 characters would be stored and rendered on the
      # organization chooser for every member.
      long = String.duplicate("a", 100_000)

      assert {:error, error} = OrganizationCreation.create(user, long)
      assert OrganizationCreation.refusal(error) == :name_too_long
      assert organization_count() == before
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/bound-where-says-both-sides"
    test "the bound is where it says it is, on both sides" do
      {user, _password} = Generators.Accounts.user()
      max = OrganizationCreation.name_max_length()
      at_bound = String.pad_trailing(unique_name("edge"), max, "x")

      assert String.length(at_bound) == max
      assert {:ok, _created} = OrganizationCreation.create(user, at_bound)

      assert {:error, error} = OrganizationCreation.create(user, at_bound <> "x")
      assert OrganizationCreation.refusal(error) == :name_too_long
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/control-formatting-characters-refused-passed",
           "tenancy/FR-029/S2"
         ]
    test "control and formatting characters are refused, not passed to PostgreSQL" do
      {user, _password} = Generators.Accounts.user()
      before = organization_count()

      # A NUL that reaches PostgreSQL comes back as an unclassified error -- a
      # 422 about a character the person could not see.
      # The zero-width space and the right-to-left override are here because
      # they are the ones that make one name render as another.
      #
      # ⚠️ Every one of these puts the character in the **middle**. Leading and
      # trailing whitespace is trimmed before this check reaches it, so
      # `"\tacme"` would pass and would prove nothing about the rule.
      for hostile <- [
            "acme\0ltd",
            "acme\nltd",
            "acme\tltd",
            "acme\x7Fltd",
            "acme\u200Bltd",
            "acme\u202Eltd"
          ] do
        assert {:error, error} = OrganizationCreation.create(user, hostile)

        assert OrganizationCreation.refusal(error) == :name_invalid_characters,
               "#{inspect(hostile)} was not refused as a name with invalid characters"
      end

      assert organization_count() == before
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/name-whitespace-name",
           "tenancy/FR-029/S3"
         ]
    test "a name that is only whitespace is not a name" do
      {user, _password} = Generators.Accounts.user()

      # ⚠️ `min_length: 1` on the attribute accepts this, which is why the
      # constraint is not the rule: three spaces is three characters long.
      for blank <- ["   ", "  ", "   "] do
        assert {:error, error} = OrganizationCreation.create(user, blank)
        assert OrganizationCreation.refusal(error) == :name_required
      end
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/unicode-line-separator-refused-cc"
    test "a Unicode line separator is refused, which Cc and Cf do not cover" do
      {user, _password} = Generators.Accounts.user()

      # `U+2028` and `U+2029` are `Zl` and `Zp`, in neither `Cc` nor `Cf`, not
      # at an edge so trimming does not reach them, and render on the chooser.
      for separator <- ["acme\u2028ltd", "acme\u2029ltd"] do
        assert {:error, error} = OrganizationCreation.create(user, separator)
        assert OrganizationCreation.refusal(error) == :name_invalid_characters
      end
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/name-valid-utf-8-refusal",
           "tenancy/FR-029/S4"
         ]
    test "a name that is not valid UTF-8 is a refusal rather than a crash" do
      {user, _password} = Generators.Accounts.user()

      # ⚠️ `String.match?/2` with the `u` modifier **raises** on a bare `0xFF`,
      # which `String.length/1` and `String.trim/1` accept: the validator must
      # state a reason here, not crash.
      assert {:error, error} = OrganizationCreation.create(user, <<0xFF>>)
      assert OrganizationCreation.refusal(error) == :name_invalid_characters

      assert {:error, error} = OrganizationCreation.create(user, "acme" <> <<0xFF>> <> "ltd")
      assert OrganizationCreation.refusal(error) == :name_invalid_characters
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/name-validated-name-gets-stored"
    test "the name that was validated is the name that gets stored" do
      {user, _password} = Generators.Accounts.user()
      trimmed = unique_name("padded")
      padded = "  " <> trimmed <> "  "

      # ⚠️ `Lagrange.Tenancy.TenantName.validate/1` returns `{:ok, trimmed}`; a
      # caller that discards it checks `"acme"` and stores `"  acme  "`.
      assert {:ok, stored} =
               Lagrange.Tenancy.provision_tenant(padded, %{created_by_id: user.id},
                 authorize?: false
               )

      assert stored.name == trimmed,
             "the row stored #{inspect(stored.name)}, which is not the name the rule accepted"
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/padded-name-trimmed-form-one"
    test "a padded name and its trimmed form are one organization, not two" do
      {founder, _password} = Generators.Accounts.user()
      trimmed = unique_name("spoofable")

      assert {:ok, %{tenant: first}} =
               OrganizationCreation.create(founder, "  " <> trimmed <> "  ")

      # ⚠️ With the untrimmed form stored, `unique_name` never matches and this
      # call founds a **second** organization rendering identically on the
      # chooser -- the spoofing surface `FR-054` names.
      assert {:ok, %{tenant: again, founded?: false}} =
               OrganizationCreation.create(founder, trimmed)

      assert again.id == first.id

      assert organization_count(trimmed) == 1,
             """
             #{organization_count(trimmed)} organizations are named
             #{inspect(trimmed)} after one padded submission and one plain one.
             """

      assert first.name == trimmed
    end

    @tag subject: "Lagrange.Accounts.OrganizationCreation/rule-holds-path-stores-name"
    test "the rule holds on every path that stores a name, not only this one" do
      {user, _password} = Generators.Accounts.user()

      # ⚠️ **The whole of `FR-054`'s amendment.** Every rule self-serve applies
      # also holds on the attribute, so operator paths -- including the one
      # this file's own `strand/2` provisions through -- cannot store it either.
      for hostile <- ["operator\0ltd", "operator\u2028ltd", "   ", <<0xFF>>] do
        assert {:error, _error} =
                 Lagrange.Tenancy.provision_tenant(hostile, %{created_by_id: user.id},
                   authorize?: false
                 ),
               "#{inspect(hostile)} was storable through the operator path"
      end

      long = String.duplicate("a", 100_000)

      assert {:error, _error} =
               Lagrange.Tenancy.provision_tenant(long, %{created_by_id: user.id},
                 authorize?: false
               )
    end
  end

  # ---------------------------------------------------------------------------
  # FR-048. What every terminal outcome emits
  # ---------------------------------------------------------------------------

  describe "what creation emits (FR-048)" do
    setup do
      handler = "organization-creation-test-#{System.unique_integer([:positive])}"
      test = self()

      :ok =
        :telemetry.attach_many(
          handler,
          Lagrange.Accounts.Telemetry.events(),
          fn event, _measurements, metadata, _config ->
            send(test, {:telemetry, event, metadata})
          end,
          nil
        )

      on_exit(fn -> :telemetry.detach(handler) end)
      :ok
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/founding-emits-created-once-re",
           "tenancy/FR-026/S1"
         ]
    test "a founding emits :created once, and a re-submission does not emit it again" do
      {user, _password} = Generators.Accounts.user()
      name = unique_name("counted")

      assert {:ok, %{tenant: tenant, founded?: true}} = OrganizationCreation.create(user, name)

      assert_receive {:telemetry, [:lagrange, :accounts, :organization, :created],
                      %{user_id: user_id, tenant_id: tenant_id}}

      assert user_id == user.id
      assert tenant_id == tenant.id

      # ⚠️ Three calls, one organization, one `:created` event: a double-click
      # must not read as two organizations founded.
      assert {:ok, %{founded?: false}} = OrganizationCreation.create(user, name)
      assert {:ok, %{founded?: false}} = OrganizationCreation.create(user, name)

      assert_receive {:telemetry, [:lagrange, :accounts, :organization, :existing], %{}}
      assert_receive {:telemetry, [:lagrange, :accounts, :organization, :existing], %{}}

      refute_received {:telemetry, [:lagrange, :accounts, :organization, :created], %{}},
                      "a re-submission that founded nothing emitted a creation event"
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/refusal-emits-refused-reason",
           "tenancy/FR-026/S2"
         ]
    test "a refusal emits :refused with its reason" do
      {user, _password} = Generators.Accounts.user()

      assert {:error, _error} = OrganizationCreation.create(user, "   ")

      assert_receive {:telemetry, [:lagrange, :accounts, :organization, :refused],
                      %{user_id: user_id, reason: :name_required}}

      assert user_id == user.id
    end

    @tag subject: [
           "Lagrange.Accounts.OrganizationCreation/infrastructure-failure-emits-failed-refusal",
           "tenancy/FR-026/S3"
         ]
    test "an infrastructure failure emits :failed, and is not a refusal" do
      # ⚠️ An account that does not exist. The grant's `user_id` is a real
      # foreign key, so this fails inside `adopt/3`, past every refusal, and
      # must still emit its terminal event.
      ghost = %Lagrange.Accounts.User{id: Ash.UUID.generate()}
      name = unique_name("no-such-account")

      assert {:error, error} = OrganizationCreation.create(ghost, name)

      assert_receive {:telemetry, [:lagrange, :accounts, :organization, :failed],
                      %{stage: stage, user_id: user_id} = metadata}

      assert stage == :adoption_failed
      assert user_id == ghost.id

      # ⚠️ **The handle.** `:adoption_failed` is the one stage that leaves a row
      # behind, so its event names the wreckage: an operator reading it has
      # something to go and look at.
      wreck = Ash.read_one!(Ash.Query.filter(Tenant, name == ^name), authorize?: false)

      refute is_nil(wreck), "this test is not producing the state it claims to"
      assert metadata.tenant_id == wreck.id

      # It is the platform's own identifier -- a UUID it generated. Nothing the
      # tenant owns, and the name the person typed in particular does not
      # travel.
      refute Map.has_key?(metadata, :name)

      # ⚠️ And the wreckage this test constructs does not get to stand: a
      # leftover `:provisioning` row is exactly the state `FR-052` is about.
      #
      # Aged past the grace window first, because a fresh one is
      # indistinguishable from a provision still in flight and must not be
      # touched by anybody. That is the whole of the grace period's job.
      wreck = backdate(wreck)

      {:ok, reported} = Lagrange.Tenancy.stranded_tenants()

      assert wreck.id in Enum.map(reported, & &1.id),
             "the row this failure stranded is invisible to reconciliation"

      {recoverer, _password} = Generators.Accounts.user()

      # A failed adoption's name never held anybody else's: names are unique
      # per founder. The platform sweep still clears the wreck.
      sweep()

      assert {:ok, %{tenant: replacement}} = OrganizationCreation.create(recoverer, name),
             "the name a failed adoption stranded could not be used by anybody"

      refute replacement.id == wreck.id

      assert is_nil(OrganizationCreation.refusal(error)),
             """
             An infrastructure failure came back as a refusal.

             `FR-048`: a refused creation must be distinguishable from one that
             failed. `refusal/1` answering `nil` is how a caller tells them
             apart: a caller turns that `nil` into a server error rather than an
             answer about the person's own input.
             """

      refute_received {:telemetry, [:lagrange, :accounts, :organization, :refused], %{}}
    end
  end

  # ---------------------------------------------------------------------------

  # Wreckage, made the way the real thing is made: provision for real, then put
  # the row's age past the grace period.
  #
  # There is one shape of wreckage: a `:provisioning` row nobody is
  # provisioning. `strand/2` and `half_provisioned/3` both make it; they stay
  # separate because the tests that use them are about different requirements.
  defp strand(user, name), do: half_provisioned(user, name)

  defp half_provisioned(user, name, opts \\ []) do
    age_seconds = Keyword.get(opts, :age_seconds, 3_600)

    {:ok, tenant} =
      Lagrange.Tenancy.provision_tenant(name, %{created_by_id: user.id}, authorize?: false)

    if age_seconds > 0, do: backdate(tenant, age_seconds), else: stored_tenant(tenant.id)
  end

  # A row in every respect like a live provision except for its age, which the
  # caller chooses. It proves the grace period is load-bearing.
  defp fabricate_provisioning(user, name, age_seconds: age_seconds) do
    {:ok, tenant} =
      Lagrange.Tenancy.provision_tenant(name, %{created_by_id: user.id}, authorize?: false)

    if age_seconds > 0, do: {:ok, backdate(tenant, age_seconds)}, else: {:ok, tenant}
  end

  # Puts a live provisioning claim back on a row, written directly: the state
  # under test is one a *running* provision is in, and a test cannot hold one
  # open across a call that blocks until it finishes.
  defp claim(tenant) do
    {:ok, _result} =
      Ecto.Adapters.SQL.query(
        Lagrange.Platform.TestRepo,
        "UPDATE tenants SET provision_claim_expires_at = now() AT TIME ZONE 'utc' + " <>
          "($1 || ' seconds')::interval WHERE id = $2",
        [to_string(Lagrange.Tenancy.provision_claim_seconds()), Ecto.UUID.dump!(tenant.id)]
      )

    stored_tenant(tenant.id)
  end

  defp backdate(tenant, seconds \\ 3_600) do
    {:ok, _result} =
      Ecto.Adapters.SQL.query(
        Lagrange.Platform.TestRepo,
        "UPDATE tenants SET inserted_at = inserted_at - ($1 || ' seconds')::interval WHERE id = $2",
        [to_string(seconds), Ecto.UUID.dump!(tenant.id)]
      )

    stored_tenant(tenant.id)
  end

  # The whole platform sweep: the pass that reports, and then the pass that
  # destroys what it reported.
  #
  # Two passes, because `FR-052`'s fourth amendment forbids the pass that emits
  # a signal from destroying its evidence: `Lagrange.Tenancy.Workers.TenancyReconciler`
  # queues an `Lagrange.Tenancy.Workers.StrandedTenantDiscard` per row. Tests here
  # are about the *promise*, a stranded name frees itself; the split itself is
  # driven apart in `Lagrange.Tenancy.Workers.TenancyReconcilerTest`.
  defp sweep do
    assert :ok = Lagrange.Tenancy.Workers.TenancyReconciler.perform(%Oban.Job{args: %{}})
    Oban.drain_queue(queue: :tenancy_reconcile)
  end

  defp organization_count do
    Tenant |> Ash.read!(authorize?: false) |> length()
  end

  # `Lagrange.Tenancy.Validations.WithinFoundingBound`'s own refusal, recognised by
  # the field it refuses on and the sentence it refuses with. Deliberately not a
  # match on the whole error: the shape Ash wraps a validation failure in is
  # Ash's business and has changed before, while the field and the sentence are
  # this repository's.
  defp bound_refusal?(%{errors: errors}) when is_list(errors),
    do: Enum.any?(errors, &bound_refusal?/1)

  defp bound_refusal?(%{field: :created_by_id, message: message}) when is_binary(message),
    do: message =~ "most organizations one account may found"

  defp bound_refusal?(_other), do: false

  defp tenants_named(name) do
    Tenant
    |> Ash.Query.filter(name == ^name)
    |> Ash.read!(authorize?: false)
  end

  # Counted straight out of `pg_namespace`: **provisioning creates no schema at
  # all**, so this number never moves. No query over `tenants` can show that.
  defp tenant_schema_count do
    {:ok, %{rows: rows}} =
      Ecto.Adapters.SQL.query(
        Lagrange.Platform.TestRepo,
        "SELECT count(*) FROM pg_namespace WHERE nspname LIKE 'tenant\\_%'",
        []
      )

    rows |> List.flatten() |> hd()
  end

  defp organization_count(name) do
    Tenant
    |> Ash.Query.filter(name == ^name)
    |> Ash.read!(authorize?: false)
    |> length()
  end

  defp membership_count(user_id) do
    {:ok, memberships} = Accounts.memberships_for_user(user_id, authorize?: false)
    length(memberships)
  end
end
