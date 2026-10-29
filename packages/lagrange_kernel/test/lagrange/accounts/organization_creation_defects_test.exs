defmodule Lagrange.Accounts.OrganizationCreationDefectsTest do
  @moduledoc """
  Guards against two defects in `Lagrange.Accounts.OrganizationCreation`;
  each test states the mechanism it pins, not only the
  outcome.

  **The bound counts totals.** `organization_creation_test.exs` asserts that an
  account is refused past the bound and that it can reclaim a name its own
  failure stranded, but not the total after a reclaim.
  `Lagrange.Tenancy.FoundingBound.count/1` counts a stranded row as zero slots and
  its replacement as one, so a reclaim that skips the bound check is
  `count + 1`. These tests observe the slot-occupying count after reclaims.

  **A live provision is not wreckage.** `stranded?/1` is `:provisioning` +
  past-grace + no-members, evaluated before ownership in `observe/2`. The test
  observes that a stranger typing the name does not destroy another account's
  slow but live provisioning row.
  """
  use Lagrange.Platform.DataCase, async: true
  import Lagrange.Platform.TestSupport.Helpers, only: [stored_tenant: 1]

  require Ash.Query

  alias Lagrange.Accounts.OrganizationCreation
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Tenant

  # ---------------------------------------------------------------------------
  # Defect 1. The bound is bypassable through the reclaim path
  # ---------------------------------------------------------------------------

  describe "the bound counts totals, not individual decisions (FR-049)" do
    @tag timeout: 300_000
    @tag subject: "Lagrange.Accounts.OrganizationCreation/reclaiming-names-failures-stranded-take"
    test "reclaiming names its own failures stranded does not take the account past the bound" do
      {user, _password} = Generators.Accounts.user()
      bound = OrganizationCreation.organizations_per_account()
      wreck_count = 2

      # Step 1. Wreckage. `strand/2` provisions for real and then ages the row
      # past the grace window, so each of these rows is `:provisioning`, past
      # grace, memberless -- `stranded?/1` says yes, and
      # `Lagrange.Tenancy.FoundingBound.count/1` counts it as **zero**.
      stranded_names = for index <- 1..wreck_count, do: unique_name("wreck-#{index}")
      for name <- stranded_names, do: strand(user, name)

      assert slot_occupying_count(user) == 0,
             "wreckage occupied a slot, so this test is not exercising the path it claims to"

      # Step 2. Fill the allowance with real, working organizations.
      for index <- 1..bound do
        assert {:ok, _created} = OrganizationCreation.create(user, unique_name("slot-#{index}")),
               "creation #{index} of #{bound} failed, so the bound was never reached"
      end

      assert slot_occupying_count(user) == bound

      # Step 3. The bound is real for a fresh name. This half already passes,
      # and it is here to prove the account genuinely is at its limit before the
      # next step walks around it.
      assert {:error, error} = OrganizationCreation.create(user, unique_name("over-the-bound"))
      assert OrganizationCreation.refusal(error) == :organization_limit_reached

      # Step 4. The same account re-submits each stranded name. Each goes
      # `tenant_named` -> `observe/2` -> `stranded?/1` -> `reclaim/2` ->
      # `provision/2`, and `within_bound/1` is not on that path.
      reclaimed =
        for name <- stranded_names do
          {name, OrganizationCreation.create(user, name)}
        end

      # ── The assertion the existing suite is missing ──────────────────────────
      #
      # `organization_creation_test.exs:497` asserts the reclaim succeeds and
      # `:523` asserts wreckage does not occupy a slot. Both are true. Neither
      # adds them up, and the sum is the requirement: `FR-049` bounds how many
      # organizations one account may hold, not how many individual decisions
      # looked reasonable in isolation.
      held = slot_occupying_count(user)

      assert held <= bound,
             """
             One account holds #{held} slot-occupying organizations against a
             bound of #{bound}.

             Every one of them was obtained through the front door. The bound is
             checked in `found/2` alone; `reclaim/2` goes straight to
             `provision/2` on the stated grounds that "one row is destroyed and
             one is created, so the count cannot move". That is only true if the
             destroyed row was counted, and it was not -- `founded_count/1`
             excludes `:provisioning` rows past the grace window, which is
             exactly what a stranded row is.

             So each reclaim is count + 1, unchecked, and an account can hold as
             many organizations as it can strand names.

             reclaim outcomes: #{inspect(Enum.map(reclaimed, fn {name, result} -> {name, elem(result, 0)} end))}
             """
    end

    @tag timeout: 300_000
    @tag subject:
           "Lagrange.Accounts.OrganizationCreation/reclaiming-stranger-wreckage-take-account"
    test "reclaiming a stranger's wreckage does not take the account past the bound" do
      {owner, _password} = Generators.Accounts.user()
      {claimant, _password} = Generators.Accounts.user()

      bound = OrganizationCreation.organizations_per_account()

      # ⚠️ The wreckage belongs to another account: `FR-052` frees a stranded
      # name for anybody, and `observe/2` checks `stranded?/1` before ownership,
      # so the reclaim branch is reachable by a stranger and must be bounded.
      abandoned = unique_name("somebody-elses-wreck")
      strand(owner, abandoned)

      for index <- 1..bound do
        assert {:ok, _created} =
                 OrganizationCreation.create(claimant, unique_name("claimed-#{index}"))
      end

      assert {:error, error} = OrganizationCreation.create(claimant, unique_name("one-too-many"))
      assert OrganizationCreation.refusal(error) == :organization_limit_reached

      outcome = OrganizationCreation.create(claimant, abandoned)

      held = slot_occupying_count(claimant)

      assert held <= bound,
             """
             An account that had just been refused its sixth organization got one
             anyway, by typing the name of a row another account stranded.

             held: #{held}, bound: #{bound}
             outcome of the reclaim: #{inspect(elem(outcome, 0))}

             There is no setup here the attacker could not perform: any
             `:provisioning` row past its grace window with no members is
             reclaimable by anyone who can guess its name, and the reclaim path
             asks nothing about how many organizations the caller already holds.
             """
    end
  end

  # ---------------------------------------------------------------------------
  # Defect 2. A stranger destroys another account's live provision
  # ---------------------------------------------------------------------------

  describe "a provision that is slow is not wreckage (FR-052)" do
    @tag timeout: 300_000
    @tag subject: "Lagrange.Accounts.OrganizationCreation/stranger-typing-name-destroy-another"
    test "a stranger typing the name does not destroy another account's provisioning row" do
      {owner, _password} = Generators.Accounts.user()
      {stranger, _password} = Generators.Accounts.user()
      name = unique_name("slow-migration")

      grace = Tenancy.provisioning_grace_seconds()

      # The state under test, constructed directly: `:provisioning`, past the
      # grace window, no members. This is what a provision whose setup work is
      # *still going* looks like from the outside after
      # `Lagrange.Tenancy.provisioning_grace_seconds/0` seconds -- and it is also
      # what a dead one looks like, which is the defect. Nothing records that a
      # provision is running: no heartbeat, no lease, no start marker.
      in_flight = provisioning_in_flight(owner, name, age_seconds: grace + 60)

      assert stored_tenant(in_flight.id).state == :provisioning,
             "the row under test is not `:provisioning`"

      # A different account, who has done nothing but type a name.
      outcome = OrganizationCreation.create(stranger, name)

      refute is_nil(stored_tenant(in_flight.id)),
             """
             A stranger destroyed another account's organization row by typing
             its name.

             The destroy was reached through `observe/2` -> `stranded?/1` ->
             `reclaim/2`. The row was `:provisioning`, past the grace window and
             memberless, which is all `stranded?/1` asks -- and none of those
             three distinguish a provision that died from one whose setup work
             is simply slower than #{grace} seconds.

             The grace window is the only defence, it is a fixed timeout, and
             nothing anywhere records that a provision is still running.

             ⚠️ This used to assert on the tenant's PostgreSQL schema as well.
             `tenancy/FR-001` removed per-tenant schemas
             (`openspec/adr/0003-two-planes-two-logical-databases.md`), so the
             row is now the whole of what a stranger can destroy -- and it was
             always the more serious half: it is the tenant's identity, every
             `tenant_ref` elsewhere in the platform names this id, and
             `Lagrange.Scope` resolves through it.

             the stranger's call returned: #{inspect(elem(outcome, 0))}
             """
    end
  end

  # ---------------------------------------------------------------------------
  # Helpers. Deliberately the same shapes `organization_creation_test.exs` uses,
  # so a difference between the two files cannot be the reason one fails.
  # ---------------------------------------------------------------------------

  defp unique_name(prefix), do: "#{prefix}-#{System.unique_integer([:positive])}"

  # `Lagrange.Tenancy.FoundingBound.count/1`'s filter, restated as an oracle.
  #
  # ⚠️ Restated rather than called: asking the implementation to count would
  # pass against an implementation that miscounted.
  defp slot_occupying_count(user) do
    cutoff = DateTime.add(DateTime.utc_now(), -Tenancy.provisioning_grace_seconds(), :second)

    Tenant
    |> Ash.Query.filter(
      created_by_id == ^user.id and
        (state == :active or state == :suspended or
           (state == :provisioning and inserted_at > ^cutoff))
    )
    |> Ash.read!(authorize?: false)
    |> length()
  end

  # Wreckage: provisioned for real, aged past the grace window. It differs from
  # `provisioning_in_flight/3` below only in age.
  defp strand(user, name), do: provisioning_in_flight(user, name, age_seconds: 3_600)

  # A `:provisioning` row, aged by the caller's choice.
  defp provisioning_in_flight(user, name, age_seconds: age_seconds) do
    {:ok, tenant} = Tenancy.provision_tenant(name, %{created_by_id: user.id}, authorize?: false)

    backdate(tenant, age_seconds)
  end

  defp backdate(tenant, seconds) do
    {:ok, _result} =
      Ecto.Adapters.SQL.query(
        Lagrange.Platform.TestRepo,
        "UPDATE tenants SET inserted_at = inserted_at - ($1 || ' seconds')::interval WHERE id = $2",
        [to_string(seconds), Ecto.UUID.dump!(tenant.id)]
      )

    stored_tenant(tenant.id)
  end
end
