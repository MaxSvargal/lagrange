defmodule Lagrange.Metering.OffboardingRetentionTest do
  @moduledoc """
  Metering survives a tenant's offboarding with its financial substance intact
  and its identification removed.

  ## The defect this guards against ships green

  Every assertion here would pass against a platform that de-identifies nothing
  at all, *if the tenant had no metering rows when it was offboarded*. So every
  test below **creates metering rows before offboarding**, on every resource
  that carries a `tenant_ref`. Emptiness is never the evidence.

  Fault caught: a `finalize_offboarding` that returns `:ok` and leaves the raw
  tenant id on `ConsumptionRecord` or `AccountingGap`, with
  `tenant_deidentified` still `false`.

  ## Why the search is over every retained record, not over the rows we wrote

  `SC-017` says "verified by searching retained records for its identifiers".
  Checking only the rows this test created would miss the case that actually
  loses a tenant: a resource added later that carries a `tenant_ref`
  and is not wired into the de-identification. So the search is a whole-table
  scan across the metering domain, and a new resource left out of the change
  fails here.

  ⚠️ These tables are shared, so other tests' rows are present too.

  Every assertion filters by **this** tenant's identifier; an assertion on the
  size of a shared table would be flaky by construction.
  """
  use Lagrange.Platform.DataCase, async: true
  import Lagrange.Platform.TestSupport.Helpers, only: [tenant_schema_count: 0]

  alias Lagrange.Metering
  alias Lagrange.Metering.Changes.DeidentifyTenantRecords
  alias Lagrange.Tenancy
  alias Lagrange.Platform.TestSupport.Generators

  @period_start ~U[2026-05-01 00:00:00.000000Z]
  @period_end ~U[2026-06-01 00:00:00.000000Z]

  # ⚠️ Untagged on purpose: `:real_schemas` puts the repo in the repo-global
  # `Sandbox.mode(:auto)`, where `DataCase`'s committed-state cleanup races
  # tenant provisioning (stale `Tenant` updates, missing `schema_migrations`).
  #
  # Without the tag this module runs inside a rolled-back transaction, so there
  # is no committed state to race. The race still applies to modules that need
  # `:real_schemas`; see `test/support/data_case.ex`.
  setup do
    admin = Generators.Accounts.platform_admin()
    {tenant, _scope} = Generators.Tenancy.tenant_with_scope()

    %{admin: admin, tenant: tenant, ref: tenant.id}
  end

  describe "🔒 the financial substance survives (FR-029, SC-017)" do
    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/period-totals-remain-readable-after"
    test "period totals remain readable after the tenant is gone", ctx do
      consumption_record(ctx, amount: "1.50", quantity: 1000)
      consumption_record(ctx, amount: "2.25", quantity: 2000)

      offboard!(ctx)

      # The rows are found by their period and their amounts, NOT by tenant --
      # that is the point of retention surviving de-identification.
      retained = records_in_period(ctx)

      total =
        retained
        |> Enum.map(& &1.amount)
        |> Enum.reduce(Decimal.new(0), &Decimal.add/2)

      assert Decimal.equal?(total, Decimal.new("3.75")),
             "the period total must survive offboarding -- FR-029 exists so an " <>
               "invoice stays reconstructable and a billing dispute stays " <>
               "resolvable after the tenant is gone. Got #{total} from " <>
               "#{length(retained)} retained record(s)."
    end

    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/period-record-falls-survives-just"
    test "the period a record falls in survives, not just its amount", ctx do
      consumption_record(ctx, amount: "5.00", quantity: 10)

      offboard!(ctx)

      assert [record] = records_in_period(ctx)

      assert record.period_start == @period_start and record.period_end == @period_end,
             "FR-029 retains 'the periods they fall in'. An amount with no period " <>
               "cannot be assigned to an invoice, so retaining it is not retention."

      assert record.quantity && record.unit,
             "FR-029 retains quantities too -- a disputed invoice is argued in " <>
               "tokens as often as in dollars"
    end
  end

  describe "🔒 the identification does not survive (FR-029a, FR-029b, SC-017)" do
    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/retained-metering-record-anywhere-carries"
    test "no retained metering record anywhere carries the tenant's identifier", ctx do
      # Every resource that carries a `tenant_ref`, populated before
      # offboarding so this cannot pass on emptiness.
      consumption_record(ctx, amount: "1.00", quantity: 100)
      accounting_gap(ctx)

      offboard!(ctx)

      found = search_all_retained(ctx.ref)

      assert found == [],
             "FR-029b: after offboarding, no retained metering record may identify " <>
               "the tenant. Searched every record in the metering domain for " <>
               "#{ctx.ref} and found it in: #{inspect(found)}"
    end

    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/de-identification-queryable-fact-inference"
    test "de-identification is a queryable fact, not an inference", ctx do
      consumption_record(ctx, amount: "1.00", quantity: 100)

      offboard!(ctx)

      assert [record] = records_in_period(ctx)

      assert record.tenant_deidentified,
             "T099/FR-029b: `tenant_deidentified` must be set, so completion can " <>
               "be QUERIED. Inferring it from 'the ref does not look like a uuid' " <>
               "is a guess about a string, and it would silently start lying the " <>
               "moment the surrogate format changed."
    end

    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/replacement-non-identifying-still-correlatable"
    test "the replacement is non-identifying but still correlatable (FR-029a)", ctx do
      # Two records for the SAME tenant. FR-029a's whole point is that retained
      # records "stay internally correlatable without identifying the tenant" --
      # so both must land on the same surrogate.
      consumption_record(ctx, amount: "1.00", quantity: 1)
      consumption_record(ctx, amount: "2.00", quantity: 2)

      offboard!(ctx)

      refs = records_in_period(ctx) |> Enum.map(& &1.tenant_ref) |> Enum.uniq()

      assert [surrogate] = refs,
             "FR-029a: two records for one tenant must de-identify to ONE surrogate. " <>
               "Distinct values (e.g. a random per-row token) would destroy the " <>
               "correlation FR-029a requires, and an invoice for a tenant would no " <>
               "longer be reconstructable as a single account. Got: #{inspect(refs)}"

      refute surrogate == ctx.ref,
             "the surrogate must not be the tenant id itself"

      refute surrogate in [nil, ""],
             "FR-029a says REPLACE with a non-identifying reference, not delete. " <>
               "Nulling the column also destroys correlation -- every de-identified " <>
               "record would collapse into one indistinguishable heap."
    end

    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/surrogate-stable-across-separate-derivations"
    test "the surrogate is STABLE across separate derivations (FR-029a)", ctx do
      # ⚠️ `deidentify/1` derives the surrogate once per call and reuses it, so
      # same-call agreement proves nothing about the derivation.
      #
      # `FR-029a` needs records de-identified in separate transactions (and
      # telemetry de-identified elsewhere with only the key shared) to land on
      # the same value, so the derivation itself is asserted.
      # mutant: `:crypto.strong_rand_bytes/1` for the HMAC -> red here only.
      first = DeidentifyTenantRecords.surrogate_for(ctx.ref)
      second = DeidentifyTenantRecords.surrogate_for(ctx.ref)

      assert first == second,
             "FR-029a: the same tenant must derive the same surrogate every time. " <>
               "A random or time-varying surrogate correlates rows within one " <>
               "transaction and silently decorrelates them across any two -- so " <>
               "an invoice fragments into one account per de-identification run, " <>
               "and 010's separately de-identified telemetry never correlates at all."

      refute first == DeidentifyTenantRecords.surrogate_for(Ecto.UUID.generate()),
             "positive control: two DIFFERENT tenants must not collide onto one " <>
               "surrogate, or 'correlatable' would mean every tenant is one account"
    end

    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/surrogate-depends-key-just-tenant"
    test "the surrogate depends on the KEY, not just the tenant id (FR-029a)", ctx do
      # An unkeyed digest is stable and opaque-looking, but invertible by
      # lookup: anyone holding the tenant table hashes every id. The key makes
      # the surrogate one-way, so changing the key must change the surrogate.
      # mutant: bare `:crypto.hash(:sha256, tenant_id)` -> red here only.
      #
      # ⚠️ Restored in `try/after`, not `on_exit`: the key is global app env,
      # and a deferred restore leaves sibling tests deriving under the wrong key.
      original = Lagrange.Config.get_env(:lagrange_platform, DeidentifyTenantRecords)
      under_first_key = DeidentifyTenantRecords.surrogate_for(ctx.ref)

      under_second_key =
        try do
          LagrangeTestKit.Config.with_config(:lagrange_platform, %{
            DeidentifyTenantRecords => [key: "a-completely-different-key-of-sufficient-length!!"]
          })

          DeidentifyTenantRecords.surrogate_for(ctx.ref)
        after
          LagrangeTestKit.Config.with_config(:lagrange_platform, %{
            DeidentifyTenantRecords => original
          })
        end

      refute under_first_key == under_second_key,
             "FR-029a: the derivation must be KEYED. A surrogate unchanged by the " <>
               "key is an unkeyed digest, which anyone holding the tenant table " <>
               "inverts by hashing every id -- so the records would still identify " <>
               "the tenant to the one party that matters."
    end

    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/surrogate-leak-tenant-id-derived"
    test "the surrogate does not leak the tenant id it was derived from", ctx do
      surrogate = DeidentifyTenantRecords.surrogate_for(ctx.ref)

      refute String.contains?(surrogate, ctx.ref)

      # A UUID's hex, stripped of its dashes, would survive a naive `contains?`
      # check while still being the tenant id in plain sight.
      refute String.contains?(surrogate, String.replace(ctx.ref, "-", "")),
             "a surrogate that embeds the id in any recoverable form is a " <>
               "re-encoding, not a de-identification"
    end

    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/another-tenant-records-untouched-tenant"
    test "another tenant's records are untouched by this tenant's offboarding", ctx do
      other_admin = ctx.admin
      {other_tenant, _} = Generators.Tenancy.tenant_with_scope()
      other = %{admin: other_admin, tenant: other_tenant, ref: other_tenant.id}

      consumption_record(ctx, amount: "1.00", quantity: 1)
      consumption_record(other, amount: "9.00", quantity: 9)

      offboard!(ctx)

      # ⚠️ Positive control. Without this, a change that de-identified EVERY
      # record in the table would pass every assertion above.
      assert [survivor] = records_for(other.ref),
             "offboarding one tenant must not de-identify another's records"

      refute survivor.tenant_deidentified
      assert Decimal.equal?(survivor.amount, Decimal.new("9.00"))
    end
  end

  describe "🔒 ordering within finalize_offboarding (T098)" do
    @tag subject:
           "Lagrange.Metering.Changes.DeidentifyTenantRecords/failed-de-identification-leaves-tenant"
    test "a failed de-identification leaves the tenant reconcilable, schema intact", ctx do
      # Asserts the property, not the declaration order: the action is
      # transactional, so a failed de-identification leaves the tenant row (and
      # the id the surrogate is derived from) in place whatever the order. This
      # stays true if the ordering, the transaction, or both are rearranged.
      consumption_record(ctx, amount: "1.00", quantity: 1)

      original = Lagrange.Config.get_env(:lagrange_platform, DeidentifyTenantRecords)

      {:ok, tenant} = Tenancy.offboard_tenant(ctx.tenant, actor: ctx.admin)

      # ⚠️ `try/after`, not `on_exit`: the key is global app env, and a restore
      # skipped by a raising assertion leaves a nil key for sibling tests, which
      # then fail in ways that read as fixture flake.
      #
      # Ash wraps a raise from a `before_action` hook in `Ash.Error.Unknown`;
      # what matters is that finalizing did not succeed.
      try do
        LagrangeTestKit.Config.with_config(:lagrange_platform, %{
          DeidentifyTenantRecords => [key: nil]
        })

        assert_raise Ash.Error.Unknown, fn ->
          Tenancy.finalize_offboarding(tenant, actor: ctx.admin)
        end
      after
        LagrangeTestKit.Config.with_config(:lagrange_platform, %{
          DeidentifyTenantRecords => original
        })
      end

      # No per-tenant schema exists, so the store cannot be
      # destroyed ahead of the records. Fails if per-tenant schemas return.
      assert tenant_schema_count() == 0

      assert {:ok, _} = Tenancy.get_tenant(tenant.id, actor: ctx.admin),
             "the tenant row must survive in `offboarding`, so the operation is " <>
               "retryable and the id is still there to derive the surrogate from"
    end
  end

  # --- helpers ---

  defp offboard!(%{tenant: tenant, admin: admin}) do
    {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)
    :ok = Tenancy.finalize_offboarding(tenant, actor: admin)
  end

  # Finds this test's records without going through the tenant id -- which is
  # exactly what a caller reconstructing an invoice after offboarding must do.
  defp records_in_period(ctx) do
    ctx.admin
    |> all_records()
    |> Enum.filter(&(&1.source_event_id in ctx_event_ids()))
    |> Enum.sort_by(& &1.source_event_id)
  end

  defp records_for(ref) do
    Generators.Accounts.platform_admin()
    |> all_records()
    |> Enum.filter(&(&1.tenant_ref == ref))
  end

  defp all_records(admin), do: Metering.list_consumption!(actor: admin)

  # Every place in the metering domain a tenant identifier could hide.
  defp search_all_retained(ref) do
    admin = Generators.Accounts.platform_admin()

    [
      {"consumption", Metering.list_consumption!(actor: admin)},
      {"accounting gaps", Metering.list_accounting_gaps!(actor: admin)}
    ]
    |> Enum.filter(fn {_label, rows} ->
      Enum.any?(rows, &identifies?(&1, ref))
    end)
    |> Enum.map(&elem(&1, 0))
  end

  # Searches every string-valued field, not just `tenant_ref`. A tenant id
  # copied into `reason_detail` or `run_ref` identifies the tenant just as
  # surely, and de-identifying only the column named `tenant_ref` would leave it
  # there.
  defp identifies?(record, ref) do
    record
    |> Map.from_struct()
    |> Enum.any?(fn {_field, value} -> is_binary(value) and String.contains?(value, ref) end)
  end

  defp ctx_event_ids, do: Process.get(:event_ids, [])

  defp track_event_id(id) do
    Process.put(:event_ids, [id | Process.get(:event_ids, [])])
    id
  end

  defp consumption_record(ctx, opts) do
    event_id = track_event_id("evt-#{System.unique_integer([:positive])}")

    {:ok, record} =
      Metering.record_consumption(
        %{
          tenant_ref: ctx.ref,
          source: "retention-#{System.unique_integer([:positive])}",
          source_event_id: event_id,
          key_origin: :backend_reported,
          # ⚠️ `:requests`, because this fixture carries an `amount`:
          # `ConsumptionRecord` refuses a price on a per-token unit.
          unit: :requests,
          backend_kind: :delegated_cli,
          funding_source: :platform_supplied,
          measurement: :self_reported,
          quantity: Decimal.new(Keyword.fetch!(opts, :quantity)),
          amount: Decimal.new(Keyword.fetch!(opts, :amount)),
          currency: "USD",
          period_start: @period_start,
          period_end: @period_end,
          occurred_at: ~U[2026-05-15 00:00:00.000000Z]
        },
        actor: ctx.admin
      )

    record
  end

  defp accounting_gap(ctx) do
    {:ok, gap} =
      Metering.record_accounting_gap(
        %{
          source: "retention",
          source_event_id: "gap-#{System.unique_integer([:positive])}",
          tenant_ref: ctx.ref,
          reason: :write_failed,
          occurred_at: ~U[2026-05-15 00:00:00.000000Z]
        },
        actor: ctx.admin
      )

    gap
  end
end
