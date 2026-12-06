defmodule Lagrange.Metering.ConsumptionRecord do
  @moduledoc """
  One unit of consumption: what was used, how much, what it cost, and on whose
  behalf. Append-only, idempotent, and it outlives the tenant it describes.

  No `multitenancy` block, on purpose: see `Lagrange.Metering`. A `:context`
  strategy would destroy billing evidence at offboarding.

  The unique index on `[:source, :source_event_id]` arbitrates idempotence,
  since check-then-act races. `source_event_id` is assigned when the work is
  performed, not when reported, or every retry would be a new record.
  `req_llm`'s telemetry `request_id` is process-local, so it cannot be the key.

  Unmeterable is not zero: `quantity` is present unless `measurement` is
  `:unmeterable`, and absent when it is.

  `funding_source` has four members: platform, tenant, a subscription (the
  CLI reports `apiKeySource: "none"`), and a credential the harness held. No
  member means "unknown": `Cli.Events.funding_source/2`'s `:unknown` becomes
  an `AccountingGap`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Metering,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("consumption_records")

    custom_indexes do
      # Invoice reconstruction sums one tenant's period in one currency.
      index([:tenant_ref, :currency, :occurred_at], name: "consumption_records_reconcile")
      # A period's totals, across currencies.
      index([:tenant_ref, :occurred_at], name: "consumption_records_period")
      # The rows a standing has not counted yet (`metering/FR-038`).
      index([:tenant_ref, :inserted_at], name: "consumption_records_recent", concurrently: true)
      # One run's rows, and its models: the operator's run page
      # (`admin-console/FR-055`). A row with no run is left out.
      index([:run_ref, :model_ref],
        name: "consumption_records_by_run",
        where: "run_ref IS NOT NULL",
        concurrently: true
      )

      # One application's platform-funded month, which the AI gateway sums on
      # every request (`metering/FR-028`).
      index([:tenant_ref, :project_ref, :occurred_at],
        name: "consumption_records_platform_project",
        where: "funding_source = 'platform_supplied' AND project_ref IS NOT NULL",
        concurrently: true
      )
    end
  end

  # The per-token units, named once so the closed set and the no-amount
  # validation below cannot drift apart.
  @token_units [
    :input_tokens,
    :output_tokens,
    :cached_input_tokens,
    :cache_creation_tokens,
    :reasoning_tokens,
    :image_output_tokens
  ]

  # `:requests` is the whole invocation: one call, one row, and the only unit
  # that may carry money. `:embedding_tokens` is recorded and never counted
  # toward the allowance (`metering/FR-028`).
  @units @token_units ++ [:requests, :embedding_tokens]

  # Load-bearing: these rows sit in the public schema beside every other
  # tenant's, so this block is the whole of the isolation.
  policies do
    # `Lagrange.Resource.OperatorAccess` prepends the platform-admin bypass.
    # A tenant reads only its own consumption. `tenant_ref` is an opaque
    # string, not a foreign key, so the row stays readable after the tenant
    # is deleted.
    policy action_type(:read) do
      authorize_if(expr(tenant_ref == ^context(:tenant_id)))
    end

    policy action(:period_totals) do
      authorize_if(Lagrange.Metering.Checks.TotalsForOwnTenant)
    end

    # Writes are the platform's alone; a tenant that could write here could
    # write its own invoice.
    policy action_type([:create, :update, :destroy]) do
      forbid_unless(actor_attribute_equals(:platform_admin?, true))
      authorize_if(always())
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_ref)
    kept("metering/FR-029: de-identified by finalize, kept for invoices and audits")
  end

  attributes do
    uuid_v7_primary_key(:id)

    # `trim?: false` on opaque refs: trimming rewrites the value, so lookups
    # silently miss.
    attribute :source, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false)
    end

    attribute :source_event_id, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false)
    end

    # Whether the producer supplied the idempotency key or we minted one. A
    # synthesized key cannot collapse a producer's duplicate.
    attribute :key_origin, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:backend_reported, :platform_synthesized])
    end

    attribute :tenant_ref, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false)
    end

    attribute(:project_ref, :string, public?: true, constraints: [trim?: false])

    # Opaque so changes to run identity do not reach into metering.
    attribute(:run_ref, :string, public?: true, constraints: [trim?: false])

    # The stage and call (`plan`, `execute`, `repair`) of the run that spent
    # this unit (`metering/FR-026`). Opaque, like `run_ref`. Nil reads as
    # "unattributed", still counted in its run's total.
    attribute(:stage_ref, :string, public?: true, constraints: [trim?: false])
    attribute(:call, :string, public?: true, constraints: [trim?: false])

    # True once `tenant_ref` holds a non-identifying value after offboarding.
    attribute :tenant_deidentified, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    # Nullable only when measurement is :unmeterable, enforced below.
    attribute(:quantity, :decimal, public?: true)

    # Follows `req_llm`'s normalized usage map. Cached and cache-creation
    # tokens stay separate because they are priced differently.
    attribute :unit, :atom do
      allow_nil?(false)
      public?(true)

      constraints(one_of: @units)
    end

    # Nullable: unknown stays unknown rather than being defaulted into a lie.
    attribute(:model_ref, :string, public?: true, constraints: [trim?: false])
    attribute(:backend_ref, :string, public?: true, constraints: [trim?: false])

    # The instructions a model call ran under, on an `:api` call's rows
    # (`model-access/FR-050`).
    attribute(:prompt_version, :string, public?: true, constraints: [trim?: false])

    # `:direct_api` stays though nothing produces it: stored rows carry it and
    # their invoices must stay reconstructable. `:platform_tool` is a call the
    # platform made for an agent or a person, such as an image generation
    # (`metering/FR-027`). Each value a writer records is a row's `recorded_as`
    # in model access's guarantee table (`model-access/FR-052`).
    attribute :backend_kind, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:api, :direct_api, :delegated_cli, :platform_tool])
    end

    # Who paid. Only platform-supplied consumption is ours to bill.
    attribute :funding_source, :atom do
      allow_nil?(false)
      public?(true)

      constraints(
        one_of: [
          :platform_supplied,
          :tenant_supplied,
          :subscription_supplied,
          :harness_supplied
        ]
      )
    end

    # How much to trust the number. `:platform_observed` is a count the
    # platform read from a provider's reply itself, as for an image
    # generation; an agent's rows are `:self_reported` or `:unmeterable`.
    attribute :measurement, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:platform_observed, :self_reported, :unmeterable])
    end

    # Free text in its own field so it cannot erode the closed set above.
    attribute(:measurement_detail, :string, public?: true)

    # `amount` is the harness's own `total_cost_usd`, not recomputed, to avoid
    # a second pricing table. New amounts are client-side estimates; some
    # stored rows carry a platform-computed price, told apart by `measurement`.
    attribute(:amount, :decimal, public?: true)
    attribute(:currency, :string, public?: true, constraints: [trim?: false])

    # What the call costs the tenant in credits, on a platform tool's
    # `:requests` row only: priced by the platform at the prices that stood
    # when it ran (`metering/FR-027`).
    attribute(:credits, :decimal, public?: true)

    # The credit reservation covering this work: a covered row is not counted
    # in the period's credits used a second time (`metering/FR-040`).
    attribute(:credit_reservation_id, :uuid, public?: true)

    # Stored, not derived: the subscription row may not survive offboarding.
    attribute(:period_start, :utc_datetime_usec, public?: true)
    attribute(:period_end, :utc_datetime_usec, public?: true)

    # The caller knows when consumption happened; `inserted_at` is when it
    # was written down.
    attribute :occurred_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    # No `update_timestamp`. The record is append-only, like `OperationRecord`.
    create_timestamp(:inserted_at)
  end

  @doc "The units counted as tokens."
  def token_units, do: @token_units

  actions do
    action :period_totals, :map do
      description("""
      One tenant's token consumption over the half-open `[from, to)`, summed
      per funding source in one query (`metering/FR-023`).
      """)

      argument(:tenant_ref, :string, allow_nil?: false)
      argument(:from, :utc_datetime_usec, allow_nil?: false)
      argument(:to, :utc_datetime_usec, allow_nil?: false)

      run(Lagrange.Metering.Actions.PeriodTotals)
    end

    # Written out to carry a description; without the pagination block it
    # stops paginating.
    read :read do
      primary?(true)

      description("""
      The caller's tenant's consumption: what was used, how much of it, and what
      it cost.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    # A billing period is half-open, `[period_start, period_end)`: a row at
    # exactly `period_end` belongs to the next period.
    #
    # Idempotent by identity. `upsert_fields []` is not `DO NOTHING`: it
    # self-assigns `source`, preserving content but writing a dead tuple per
    # duplicate.
    create :record do
      description("""
      Records one unit of consumption, idempotently. A re-report of the same
      unit collapses onto the stored row rather than duplicating it or raising,
      and the caller learns which happened from the write's upsert metadata. A
      re-report arriving outside the stated deduplication window is a third,
      distinguishable outcome that leaves the stored quantity alone — the window
      is measured against the platform's own `inserted_at`, never the
      caller-supplied `occurred_at`, which a backdated report could otherwise
      walk past.
      """)

      upsert?(true)
      upsert_identity(:unique_consumption_unit)
      upsert_fields([])

      # How a caller learns a duplicate was collapsed. Read
      # `record.__metadata__.upsert_action` (`:insert | :update`): on
      # PostgreSQL 17 the upsert is a `MERGE`, and `:upsert_skipped` is nil
      # except when the condition below excludes the row.
      return_skipped_upsert?(true)

      # A re-report outside the deduplication window is distinguishable, not
      # new consumption. Measured against `inserted_at`, which a backdated
      # report cannot walk past.
      #
      #     first report            -> upsert_action: :insert, upsert_skipped: nil
      #     duplicate in window     -> upsert_action: :update, upsert_skipped: nil
      #     re-report out of window -> upsert_action: nil,     upsert_skipped: true
      #
      # `{:ok, record}` in every case; a late re-report leaves the stored
      # quantity unchanged.
      upsert_condition(
        expr(inserted_at > ago(^Lagrange.Metering.Bounds.deduplication_window_ms(), :millisecond))
      )

      accept([
        :source,
        :source_event_id,
        :key_origin,
        :tenant_ref,
        :project_ref,
        :run_ref,
        :stage_ref,
        :call,
        :tenant_deidentified,
        :quantity,
        :unit,
        :model_ref,
        :backend_ref,
        :prompt_version,
        :backend_kind,
        :funding_source,
        :measurement,
        :measurement_detail,
        :amount,
        :currency,
        :credits,
        :credit_reservation_id,
        :period_start,
        :period_end,
        :occurred_at
      ])

      # `set_new_attribute`, not `set_attribute` with
      # `where: [is_nil(:occurred_at)]`: Ash evaluates that `is_nil` as plain
      # Elixir (`false`), then fails using `false` as a validation module.
      change(set_new_attribute(:occurred_at, &DateTime.utc_now/0))
      change(Lagrange.Metering.Changes.DeidentifyLateWrite)
    end

    # The offboarding rewrite. No general update exists: retention depends on
    # no amount being revisable.
    update :deidentify do
      description("""
      Rewrites the tenant reference and marks the row de-identified at
      offboarding. It is the only update this resource has and it can reach
      exactly those two columns, neither of them financial: what was consumed
      stays unrevisable after the fact.
      """)

      accept([:tenant_ref, :tenant_deidentified])
    end
  end

  # No `pre_check_with`: it breaks atomic updates with `MustBeAtomic`. The
  # database enforces the identity.
  identities do
    identity(:unique_consumption_unit, [:source, :source_event_id])
  end

  # This pair enforces that unmeterable is not zero.
  validations do
    validate present(:quantity) do
      where(attribute_does_not_equal(:measurement, :unmeterable))
      message("a measured unit must record a quantity (015-FR-028)")
    end

    validate absent(:quantity) do
      where(attribute_equals(:measurement, :unmeterable))

      message(
        "an unmeterable unit must not record a quantity -- " <>
          "a zero here is indistinguishable from a measured zero (015-FR-028)"
      )
    end

    # A price is per call: it belongs on the `:requests` row alone, or
    # `SUM(amount)` multiplies it by the unit count. A rule about creating a
    # row, not a check constraint, so stored per-token rows are tolerated and
    # `:deidentify` can rewrite them. A call's rows share the nonce in
    # `"<prefix>:<unit>:<nonce>"`.
    validate absent([:amount, :currency, :credits]) do
      on([:create])
      where(attribute_in(:unit, [:embedding_tokens | @token_units]))

      message(
        "a per-token unit must not carry an amount -- a price is per CALL, and " <>
          "copying it onto each unit row multiplies the invoice by the unit count. " <>
          "Put it on the :requests row (015-FR-029, FR-051)"
      )
    end
  end
end
