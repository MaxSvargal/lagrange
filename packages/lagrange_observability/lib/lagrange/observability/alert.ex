defmodule Lagrange.Observability.Alert do
  @moduledoc """
  One alert rule's state (`observability/FR-005`): firing or
  resolved, with the burn last measured. A transition to firing records
  `:notify_operators`.

  `resolves` says who resolves it (`observability/FR-012`): `:condition`,
  the code that fired it once it sees the condition clear, or `:notice`,
  `Lagrange.Observability.Workers.SweepNotices` once its notification has
  gone out.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Observability,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, Lagrange.Resource.Effects]

  postgres do
    table("observability_alerts")
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("platform objectives and health read by operators, never by a tenant")
  end

  effects do
    effect(:notify_operators,
      on: [:fire],
      run: Lagrange.Observability.Effects.NotifyOperators,
      key: :transition_key,
      retry: 5
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :rule, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:firing)
      constraints(one_of: [:firing, :resolved])
    end

    attribute :resolves, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:condition, :notice])
    end

    attribute(:burn, :float, public?: true)

    attribute :fired_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute(:resolved_at, :utc_datetime_usec, public?: true)

    attribute :transition_key, :string do
      allow_nil?(false)
      public?(true)
    end

    timestamps()
  end

  actions do
    read :read do
      description("Every alert; operators only.")
      primary?(true)
    end

    read :firing do
      description(
        "Firing alerts whose rule starts with `prefix`; an empty prefix reads them all."
      )

      argument(:prefix, :string,
        allow_nil?: false,
        constraints: [allow_empty?: true, trim?: false]
      )

      filter(expr(state == :firing and like(rule, ^arg(:prefix) <> "%")))
    end

    read :notices do
      description("Firing alerts that resolve as a notice.")
      filter(expr(state == :firing and resolves == :notice))
    end

    create :fire do
      description("Marks the rule's alert firing; one transition, one notification.")
      accept([:rule, :resolves, :burn, :fired_at])
      upsert?(true)
      upsert_identity(:per_rule)

      upsert_fields([
        :state,
        :resolves,
        :burn,
        :fired_at,
        :resolved_at,
        :transition_key,
        :updated_at
      ])

      change(set_attribute(:state, :firing))
      change(set_attribute(:resolved_at, nil))

      change(fn changeset, _context ->
        rule = Ash.Changeset.get_attribute(changeset, :rule)
        fired_at = Ash.Changeset.get_attribute(changeset, :fired_at)

        Ash.Changeset.force_change_attribute(
          changeset,
          :transition_key,
          "#{rule}@#{DateTime.to_unix(fired_at, :microsecond)}"
        )
      end)
    end

    update :observe do
      description("Records the burn of an alert still firing.")
      accept([:burn])
    end

    update :resolve do
      description("Marks a firing alert resolved.")
      accept([:burn, :resolved_at])
      change(set_attribute(:state, :resolved))
    end
  end

  identities do
    identity(:per_rule, [:rule])
  end
end
