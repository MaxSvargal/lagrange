defmodule Lagrange.Hosting.PendingContraction do
  @moduledoc """
  The ledger of schema operations a publish withheld rather than applied.

  A drop, a rename, a narrowing type change or an operation the classifier cannot
  read is removed from the copy of the migration that runs and recorded here, so
  the deployed code's expand phase runs against the old shape. `statement` carries
  the source of the statement that was not run.

  `mark_drained` is declared and never called by publishing: draining belongs to
  the change that applies a recorded contraction.

  Owner-scoped, never schema-isolated, as every sibling in this domain.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("hosting_pending_contractions")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_pending_contractions_owner_ref_id_index",
        concurrently: true
      )
    end
  end

  policies do
    # Load-bearing, as on every sibling: not schema-isolated, so this filter is
    # the only boundary between two owners.
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :environment_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :deployment_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :migration_version, :integer do
      allow_nil?(false)
      public?(true)
    end

    attribute :operation, :atom do
      allow_nil?(false)
      public?(true)

      constraints(one_of: [:drop, :rename, :narrow_type, :unclassifiable])
    end

    attribute :statement, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:outstanding)
      constraints(one_of: [:outstanding, :drained])
    end

    attribute :recorded_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end
  end

  actions do
    read :read do
      description("Every pending contraction the actor owns.")
      primary?(true)
    end

    create :record do
      description("""
      Records one operation a publish withheld. Written as the redaction is
      made rather than after the migration runs, so a deployment that dies
      mid-migrate still leaves behind what it decided not to do.
      """)

      accept([:owner_ref])

      argument :environment_ref, :uuid do
        allow_nil?(false)
      end

      argument :deployment_ref, :uuid do
        allow_nil?(false)
      end

      argument :migration_version, :integer do
        allow_nil?(false)
      end

      argument :operation, :atom do
        allow_nil?(false)
        constraints(one_of: [:drop, :rename, :narrow_type, :unclassifiable])
      end

      argument :statement, :string do
        allow_nil?(false)
      end

      change(set_attribute(:environment_ref, arg(:environment_ref)))
      change(set_attribute(:deployment_ref, arg(:deployment_ref)))
      change(set_attribute(:migration_version, arg(:migration_version)))
      change(set_attribute(:operation, arg(:operation)))
      change(set_attribute(:statement, arg(:statement)))
    end

    read :outstanding_for_environment do
      description("""
      The debts still standing against one environment, oldest first. Oldest
      first because the operations were withheld in migration order and a
      drainer that applied them in any other order would rename a column it had
      already dropped.
      """)

      argument :environment_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(environment_ref == ^arg(:environment_ref) and state == :outstanding))
      prepare(build(sort: [migration_version: :asc, recorded_at: :asc]))
    end

    update :mark_drained do
      description("""
      Records that the withheld operation has since been applied.

      ⚠️ Nothing in `publish-to-a-named-environment` calls this. It exists so
      the ledger's end state is declared here rather than invented by whichever
      change drains first.
      """)

      # Not atomic, as on `Lagrange.Hosting.OrphanedStore`.
      require_atomic?(false)

      accept([])
      change(set_attribute(:state, :drained))
    end
  end
end
