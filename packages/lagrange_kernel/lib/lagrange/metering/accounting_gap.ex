defmodule Lagrange.Metering.AccountingGap do
  @moduledoc """
  Consumption that happened and could **not** be recorded.

  A metering failure never fails a run, so without this record the failure
  would be silent. This resource is the sole detection mechanism for an
  under-recorded account: comparing against telemetry cannot reveal a failure
  of the same source.

  The closed `reason` set lets gaps be counted, grouped and alerted on;
  anything that does not fit goes in `reason_detail`.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Metering,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("accounting_gaps")
  end

  # As in `ConsumptionRecord`, policy is the only isolation these rows have.
  policies do
    # `Lagrange.Resource.OperatorAccess` prepends the platform-admin bypass.
    policy action_type(:read) do
      authorize_if(expr(tenant_ref == ^context(:tenant_id)))
    end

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
    kept("metering/FR-029: de-identified by finalize, kept for reconciliation")
    unowned_rows("an unidentifiable unit names no organization")
  end

  attributes do
    uuid_v7_primary_key(:id)

    # Nullable only for `:unidentifiable_unit`; the validation below requires
    # it on every other gap.
    attribute(:tenant_ref, :string, public?: true, constraints: [trim?: false])

    attribute(:run_ref, :string, public?: true, constraints: [trim?: false])

    # Which producer and unit. These mirror `ConsumptionRecord`'s identity so a
    # gap can be matched against the row that eventually lands, if any.
    attribute(:source, :string, public?: true, constraints: [trim?: false])
    attribute(:source_event_id, :string, public?: true, constraints: [trim?: false])

    attribute :reason, :atom do
      allow_nil?(false)
      public?(true)

      constraints(
        one_of: [
          # The record was constructed and the write itself failed.
          :write_failed,
          # The durable buffer aged out before the write succeeded.
          :buffer_expired,
          # Consumption occurred but could not be attributed to a tenant or run.
          :unidentifiable_unit,
          # A backend returned no usage at all.
          :backend_silent,
          # The tenant is known but the funding party is not. A gap, since
          # `funding_source` has no "unknown" member; recoverable by hand.
          :unfunded_attribution,
          # Attributable and funded, but the named run was already terminal.
          :terminal_run_attribution,
          # Platform-funded consumption recorded after its billing period
          # closed. Never reported late; recorded so under-billing is visible.
          :late_for_closed_period
        ]
      )
    end

    attribute(:reason_detail, :string, public?: true)

    attribute :occurred_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    # Written out to carry a description; without the pagination block it
    # stops paginating.
    read :read do
      primary?(true)

      description("""
      The caller's tenant's accounting gaps: one row per unit of consumption
      that happened and could not be recorded.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :record do
      description("""
      Writes down consumption that happened and could not be recorded, so an
      under-recorded account is detectable rather than silent. The caller
      supplies a reason from the closed set plus whatever attribution survived
      the failure; `occurred_at` is stamped with the current time only when the
      caller did not supply one, because the caller knows when the consumption
      happened and this changeset only knows when the gap was noticed.
      """)

      accept([
        :source,
        :source_event_id,
        :tenant_ref,
        :run_ref,
        :reason,
        :reason_detail,
        :occurred_at
      ])

      # `set_new_attribute`: see `ConsumptionRecord.:record` for why.
      change(set_new_attribute(:occurred_at, &DateTime.utc_now/0))
      change(Lagrange.Metering.Changes.DeidentifyLateWrite)
    end

    # The offboarding rewrite: a gap carries a `tenant_ref` like any metering
    # row.
    update :deidentify do
      description("""
      Rewrites the tenant reference at offboarding and reaches nothing else. A
      gap is the metering row most easily forgotten, because it is the record of
      one not existing — it carries a tenant reference all the same, so it is
      scrubbed with the rest.
      """)

      accept([:tenant_ref])
    end
  end

  validations do
    # Only `:unidentifiable_unit` may omit the tenant. Written as a negation of
    # that one reason so any new reason inherits the requirement.
    validate present(:tenant_ref) do
      where(attribute_does_not_equal(:reason, :unidentifiable_unit))

      message(
        "a gap for a unit that WAS attributable must record its tenant -- " <>
          "only :unidentifiable_unit may omit it (015-FR-029e)"
      )
    end
  end
end
