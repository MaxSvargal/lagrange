defmodule Lagrange.Tenancy.Workers.TenancyReconcilerTest do
  @moduledoc """
  The sweep that frees a stranded name (017 `FR-052`, amended a fourth time).

  ## The two properties this file exists for

  `FR-052`'s fourth amendment stops naming locations and states properties over
  a set. Two of the three are about this sweep:

    * **A signal that something is wrong MUST NOT be emitted by the same pass
      that destroys the evidence.** CONFIRMED on the previous implementation:
      `perform/1` called `stranded_tenants/1`, which emits
      `:provision_claim_expired` and `:stranded_tenant`, and then three lines
      later destroyed the row that caused them — at the time, with a
      `DROP SCHEMA … CASCADE` that `tenancy/FR-001` has since removed
      (`openspec/adr/0003-two-planes-two-logical-databases.md`). An event emitted
      microseconds before the harm it describes is a receipt, not a warning, and
      that is true of whichever statement does the destroying.

    * **One predicate decides "stranded", and every consumer asks that
      predicate.** CONFIRMED: this worker filtered on
      `Stranded.abandoned_provision?/1`, a strict **superset** of `stranded?/1`
      — it omits the membership test. A `:provisioning` row *with* members
      occupies a slot, is not stranded, and was handed to the destroyer on every
      tick anyway; only a duplicated guard one layer down stopped it, and the
      row then landed in `discard_failures` every fifteen minutes forever.
  """
  use Lagrange.Platform.DataCase, async: true
  import Lagrange.Platform.TestSupport.Helpers, only: [stored_tenant: 1, tenant_schema_count: 0]

  alias Lagrange.Accounts
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.FoundingBound
  alias Lagrange.Tenancy.Stranded
  alias Lagrange.Tenancy.Telemetry
  alias Lagrange.Tenancy.Workers.TenancyReconciler

  # Each key is a condition `Lagrange.Tenancy.Stranded` names, and each value makes
  # a row that violates **only** that one. The completeness test below fails if
  # the predicate grows a condition this table does not know how to violate,
  # which is what stops the agreement test rotting into an assertion about four
  # conditions somebody has since made five.
  @violations %{
    provisioning: "has finished provisioning",
    past_grace: "is inside the grace window",
    no_live_claim: "is holding a live provisioning claim",
    memberless: "has a member in it"
  }

  describe "detecting is not destroying (FR-052)" do
    @tag subject: "Lagrange.Tenancy.Workers.TenancyReconciler/pass-reports-wreckage-pass-destroys"
    test "the pass that reports the wreckage is not the pass that destroys it" do
      {user, _password} = Generators.Accounts.user()
      wreck = strand(user, unique_name("reported-then-destroyed"))

      reported = watch(Telemetry.events())

      assert :ok = TenancyReconciler.perform(%Oban.Job{args: %{}})

      assert_receive {:telemetry, [:lagrange, :tenancy, :tenant_stranded], _measurements,
                      %{tenant_id: reported_id}}
                     when reported_id == wreck.id

      refute is_nil(stored_tenant(wreck.id)),
             """
             The sweep that reported this row destroyed it in the same pass.

             `FR-052`, amended a fourth time: "Either the pass that detects must
             not be the pass that destroys, or the detection must survive the
             destruction in a form an operator can find afterwards." An operator
             who reads `[:lagrange, :tenancy, :tenant_stranded]` and goes to look at
             the row finds it already gone, and the `:provision_claim_expired`
             signal that is supposed to say the grace constant has stopped being
             true is a receipt for a destruction that has already run.
             """

      assert [queued] = queued_discards(),
             """
             Nothing recorded the detection anywhere the destruction cannot
             reach.

             The detection has to survive the row: a queued discard names the
             row, the conditions it was detected for and when, and it outlives
             the tenant it is about.
             """

      assert queued.args["tenant_id"] == wreck.id
      assert "provisioning_did_not_finish" in queued.args["conditions"]

      # And the promise the sweep exists to keep is still kept -- by the second
      # pass, which is a different job.
      assert %{success: 1} = drain_discards()

      assert is_nil(stored_tenant(wreck.id)),
             "the discard pass did not free the name the reporting pass found"

      # ⚠️ `refute schema_exists?(wreck.schema_name)` stood here -- the row was
      # gone but its schema could outlive it. `tenancy/FR-001` removed per-tenant
      # schemas (`openspec/adr/0003-two-planes-two-logical-databases.md`), so
      # the assertion is inverted: none may exist for anyone, which also fails
      # if the discard pass starts creating or leaking one.
      assert tenant_schema_count() == 0

      _ = reported
    end

    @tag subject:
           "Lagrange.Tenancy.Workers.TenancyReconciler/per-sweep-event-counts-what-queued-rather"
    test "the per-sweep event counts what it queued rather than what it destroyed" do
      {user, _password} = Generators.Accounts.user()
      strand(user, unique_name("counted"))

      watch(Telemetry.events())

      assert :ok = TenancyReconciler.perform(%Oban.Job{args: %{}})

      assert_receive {:telemetry, [:lagrange, :tenancy, :reconciled], measurements, _metadata}

      assert measurements.stranded_tenants >= 1
      assert measurements.discards_queued == 1
      assert measurements.queue_failures == 0
    end
  end

  describe "one predicate, and every consumer asks it (FR-052)" do
    @tag subject:
           "Lagrange.Tenancy.Workers.TenancyReconciler/provisioning-row-members-never-handed-destroyer"
    test "a provisioning row with members is never handed to the destroyer" do
      {user, _password} = Generators.Accounts.user()
      occupied = strand(user, unique_name("occupied-wreck"))
      Accounts.grant_membership!(user.id, occupied.id, authorize?: false)

      refute Stranded.stranded?(stored_tenant(occupied.id)),
             "the row under test is stranded, so this test is not exercising the case it claims to"

      watch(Telemetry.events())

      assert :ok = TenancyReconciler.perform(%Oban.Job{args: %{}})

      assert_receive {:telemetry, [:lagrange, :tenancy, :reconciled], measurements, _metadata}

      assert measurements.discards_queued == 0 and measurements.queue_failures == 0,
             """
             A `:provisioning` row with a member in it was handed to the
             destroyer.

             `Lagrange.Tenancy.Stranded.stranded?/1` says no -- it has members --
             and `Lagrange.Tenancy.FoundingBound` charges the account a slot for it
             on the strength of that same answer. The sweep asked
             `abandoned_provision?/1` instead, which is the same rule with the
             membership test taken out, so it selected the row anyway and only
             the duplicated guard inside `Lagrange.Tenancy.Validations.IsStranded`
             stopped the destroy. The row then arrives in
             `discard_failures` on every tick, forever.

             measurements: #{inspect(measurements)}
             """

      assert queued_discards() == []
      refute is_nil(stored_tenant(occupied.id))
    end

    @tag subject:
           "Lagrange.Tenancy.Workers.TenancyReconciler/every-consumer-predicate-moves-condition-condition"
    test "every consumer of the predicate moves with it, condition by condition" do
      {user, _password} = Generators.Accounts.user()

      rows =
        Map.new([
          {:stranded, stranded_row(user)} | Enum.map(@violations, &violating_row(user, &1))
        ])

      watch(Telemetry.events())
      assert :ok = TenancyReconciler.perform(%Oban.Job{args: %{}})

      queued = MapSet.new(queued_discards(), & &1.args["tenant_id"])

      for {label, tenant} <- rows do
        refute is_nil(stored_tenant(tenant.id)),
               """
               The sweep destroyed the #{inspect(label)} row in the same pass
               that detected it, so there is nothing left to ask the other
               consumers about.
               """
      end

      answers =
        Map.new(rows, fn {label, tenant} ->
          stored = stored_tenant(tenant.id)

          {label,
           %{
             predicate: Stranded.stranded?(stored),
             slot: not FoundingBound.occupies_slot?(stored),
             swept: MapSet.member?(queued, stored.id)
           }}
        end)

      # The destroy is asked last, because asking it is performing it.
      answers =
        Map.new(answers, fn {label, answer} ->
          tenant = stored_tenant(Map.fetch!(rows, label).id)

          destroyed? =
            Tenancy.discard_stranded_tenant(tenant, actor: user, authorize?: false) == :ok

          {label, Map.put(answer, :destroy, destroyed?)}
        end)

      for {label, answer} <- answers do
        assert answer.predicate == answer.slot and answer.predicate == answer.swept and
                 answer.predicate == answer.destroy,
               """
               The consumers of `Lagrange.Tenancy.Stranded.stranded?/1` disagree
               about a row that differs from wreckage in exactly one condition.

               row: #{inspect(label)} (#{Map.get(@violations, label, "is wreckage")})
               predicate says stranded: #{answer.predicate}
               occupies no slot:        #{answer.slot}
               swept for discard:       #{answer.swept}
               destroy accepted it:     #{answer.destroy}

               `FR-052`, amended a fourth time: "One predicate decides
               'stranded', and every consumer asks that predicate […] The test
               that demonstrates this is one that changes the predicate and
               observes **every** consumer change with it."
               """
      end
    end

    @tag subject:
           "Lagrange.Tenancy.Workers.TenancyReconciler/predicate-has-grown-condition-file-cannot-violate"
    test "the predicate has not grown a condition this file cannot violate" do
      assert Enum.sort(Stranded.conditions()) == Enum.sort(Map.keys(@violations)),
             """
             `Lagrange.Tenancy.Stranded` names a condition that the agreement test
             above has no row for, so that test is now demonstrating agreement
             over fewer conditions than the predicate has.

             Add the missing row to `@violations` -- and to `violating_row/2` --
             rather than widening this assertion.
             """
    end
  end

  # ---------------------------------------------------------------------------

  defp unique_name(prefix), do: "#{prefix}-#{System.unique_integer([:positive])}"

  # Wreckage: provisioned for real, left in `:provisioning`, aged past the grace
  # window.
  #
  # ⚠️ It used to `DROP SCHEMA IF EXISTS "tenant_<id>" CASCADE` as well, to make
  # the row wreckage rather than merely slow. `tenancy/FR-001` removed per-tenant
  # schemas (`openspec/adr/0003-two-planes-two-logical-databases.md`), and the
  # backdated `:provisioning` row is now the whole of what "stranded" means --
  # which is what `Stranded.stranded?/1` has always actually asked.
  defp strand(user, name) do
    {:ok, tenant} = Tenancy.provision_tenant(name, %{created_by_id: user.id}, authorize?: false)

    backdate(tenant, 3_600)
  end

  defp stranded_row(user), do: strand(user, unique_name("wreck"))

  # One row per condition, each violating exactly the one it is named for.
  defp violating_row(user, {:provisioning, _label}) do
    {:ok, tenant} =
      Tenancy.provision_tenant(unique_name("finished"), %{created_by_id: user.id},
        authorize?: false
      )

    {:ok, active} = Tenancy.activate_tenant(tenant, authorize?: false)

    {:provisioning, backdate(active, 3_600)}
  end

  defp violating_row(user, {:past_grace, _label}) do
    {:ok, tenant} =
      Tenancy.provision_tenant(unique_name("too-fresh"), %{created_by_id: user.id},
        authorize?: false
      )

    {:past_grace, stored_tenant(tenant.id)}
  end

  defp violating_row(user, {:no_live_claim, _label}) do
    {:ok, tenant} =
      Tenancy.provision_tenant(unique_name("still-running"), %{created_by_id: user.id},
        authorize?: false
      )

    aged = backdate(tenant, 3_600)

    {:ok, _result} =
      Ecto.Adapters.SQL.query(
        Repo,
        "UPDATE tenants SET provision_claim_expires_at = now() AT TIME ZONE 'utc' + interval '1 hour' WHERE id = $1",
        [Ecto.UUID.dump!(aged.id)]
      )

    {:no_live_claim, stored_tenant(aged.id)}
  end

  defp violating_row(user, {:memberless, _label}) do
    wreck = strand(user, unique_name("occupied"))
    Accounts.grant_membership!(user.id, wreck.id, authorize?: false)

    {:memberless, stored_tenant(wreck.id)}
  end

  defp backdate(tenant, seconds) do
    {:ok, _result} =
      Ecto.Adapters.SQL.query(
        Repo,
        "UPDATE tenants SET inserted_at = inserted_at - ($1 || ' seconds')::interval WHERE id = $2",
        [to_string(seconds), Ecto.UUID.dump!(tenant.id)]
      )

    stored_tenant(tenant.id)
  end

  defp queued_discards do
    Repo.all(
      from(job in Oban.Job,
        where:
          job.worker == "Lagrange.Tenancy.Workers.StrandedTenantDiscard" and
            job.state == "available"
      )
    )
  end

  defp drain_discards, do: Oban.drain_queue(queue: :tenancy_reconcile)

  defp watch(events) do
    handler = "reconciler-#{System.unique_integer([:positive])}"
    test = self()

    :ok =
      :telemetry.attach_many(
        handler,
        events,
        fn event, measurements, metadata, _config ->
          send(test, {:telemetry, event, measurements, metadata})
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)

    handler
  end
end
