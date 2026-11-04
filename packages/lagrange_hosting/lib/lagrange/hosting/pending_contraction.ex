defmodule Lagrange.Hosting.PendingContraction do
  @moduledoc """
  The ledger of schema operations a publish withheld rather than applied.

  ## What the row is for

  A drop, a rename or a narrowing type change is never executed against a
  customer's store by a publish, and neither is an operation the classifier
  cannot read. It is removed from the copy of the migration that runs and
  recorded here instead, so the deployed code runs its expand phase against a
  schema that still holds the old shape.

  `statement` carries the **source of the statement that was not run**. Without
  it the ledger records that something was deferred and not what, which makes
  draining it a guess — and the thing being guessed at is a `DROP` against data
  no rollback restores.

  ## ⚠️ `mark_drained` is declared here and never called by this change

  Draining the ledger is explicitly not part of publishing: the change
  that applies a recorded contraction inherits the store snapshot this one
  dropped, and is where the destruction actually happens.

  The action exists anyway so the ledger has a **declared** end state rather
  than an implied one. A terminal state invented later by whichever change
  drains first is a second vocabulary for one lifecycle, and this domain
  already records what that costs.

  ## Owner-scoped, never schema-isolated

  As `Lagrange.Hosting.Artifact` and every other sibling in this domain.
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

    # Which deployment withheld it. The environment says where the debt is; the
    # deployment says which publish incurred it, which is what a reader needs
    # to find the migration file the redaction diverged from.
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

      # ⚠️ `:unclassifiable` stays separate from the three operations: merging
      # them would leave the ledger unable to tell real debts from the
      # classifier being careful about an operation it could not read.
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

      # Not atomic for the reason `Lagrange.Hosting.OrphanedStore` records on its
      # own updates: the caller already holds the record it read through
      # `:outstanding_for_environment`.
      require_atomic?(false)

      accept([])
      change(set_attribute(:state, :drained))
    end
  end
end
