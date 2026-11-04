defmodule Lagrange.Hosting.Attachment do
  @moduledoc """
  One holder's claim on an environment and the sandbox it works in, and that
  sandbox's release once the holder detaches (`sandbox/FR-251`). The holder
  is an opaque uuid; hosting matches it and never reads it.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("hosting_attachments")

    custom_indexes do
      index([:environment_id],
        name: "hosting_attachments_one_holder_per_environment",
        unique: true,
        where: "detached_at IS NULL AND attached_at IS NOT NULL",
        message: "this environment already has a run in progress"
      )

      index([:environment_id, :id], name: "hosting_attachments_environment_id_id_index")
      index([:owner_ref, :id], name: "hosting_attachments_owner_ref_id_index")

      index([:release_retry_at],
        name: "hosting_attachments_due_release_index",
        where: "detached_at IS NOT NULL AND released_at IS NULL"
      )
    end
  end

  policies do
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

    attribute :holder_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute(:environment_id, :uuid, public?: true)
    attribute(:sandbox_ref, :string, public?: true)

    attribute :provisioned?, :boolean do
      allow_nil?(false)
      default(false)
      public?(true)
    end

    attribute(:attached_at, :utc_datetime_usec, public?: true)
    attribute(:start_commit_sha, :string, public?: true)
    attribute(:migrations_before, {:array, :integer}, public?: true)
    attribute(:restore, :map, public?: true)
    attribute(:detached_at, :utc_datetime_usec, public?: true)
    attribute(:released_at, :utc_datetime_usec, public?: true)

    attribute :release_attempts, :integer do
      allow_nil?(false)
      default(0)
      public?(true)
    end

    attribute(:release_retry_at, :utc_datetime_usec, public?: true)
    attribute(:release_failure, :string, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    read :read do
      description("Attachments, filtered to the actor's owner.")
      primary?(true)
    end

    read :for_holder do
      description("The attachment a holder made, or nothing.")
      get?(true)

      argument :holder_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(holder_ref == ^arg(:holder_ref)))
    end

    read :occupant do
      description("The attachment that holds an environment now, or nothing.")
      get?(true)

      argument :environment_id, :uuid do
        allow_nil?(false)
      end

      filter(
        expr(
          environment_id == ^arg(:environment_id) and is_nil(detached_at) and
            not is_nil(attached_at)
        )
      )
    end

    read :due do
      description("Detached attachments whose release is due, oldest first.")

      filter(
        expr(
          not is_nil(detached_at) and is_nil(released_at) and not is_nil(release_retry_at) and
            release_retry_at <= now()
        )
      )

      prepare(build(sort: [id: :asc], limit: 500))
    end

    create :attach do
      description("""
      Attaches a holder to an environment, refused while another holder is
      attached to it.
      """)

      accept([:owner_ref, :holder_ref, :environment_id])
      change(set_attribute(:attached_at, &DateTime.utc_now/0))
    end

    create :reserve do
      description("""
      Names the environment, and any sandbox, a holder will attach to, without
      holding it: a holder waiting to start keeps its environment, and another
      holder may attach meanwhile.
      """)

      accept([:owner_ref, :holder_ref, :environment_id, :sandbox_ref, :provisioned?])
    end

    update :take_up do
      description("""
      Attaches a reserved holder to its environment, refused while another
      holder is attached to it.
      """)

      accept([:environment_id])
      change(set_attribute(:attached_at, &DateTime.utc_now/0))
    end

    create :backfill do
      description("""
      Writes an attachment whole, as a holder recorded it before attachments
      existed; for the one-time backfill.
      """)

      accept([
        :owner_ref,
        :holder_ref,
        :environment_id,
        :attached_at,
        :sandbox_ref,
        :provisioned?,
        :start_commit_sha,
        :migrations_before,
        :restore,
        :detached_at,
        :released_at,
        :release_attempts,
        :release_retry_at,
        :release_failure
      ])
    end

    update :record_sandbox do
      description("Records the sandbox the holder works in and whether it provisioned it.")
      accept([:sandbox_ref, :provisioned?])
    end

    update :record_start do
      description("Records the workspace head and applied migrations at the holder's start.")
      accept([:start_commit_sha, :migrations_before])
    end

    update :record_restore do
      description("Records what restoring the holder's workspace did.")
      accept([:restore])
    end

    update :detach do
      description("""
      Ends the holder's claim. With `release?`, its sandbox is left to the
      release sweep; without, it is kept and nothing is left to release.
      """)

      require_atomic?(false)

      argument :release?, :boolean do
        allow_nil?(false)
        default(true)
      end

      argument(:at, :utc_datetime_usec)

      change(Lagrange.Hosting.Changes.Detach)
    end

    update :finish_release do
      description("Records that the holder's sandbox was released.")
      change(set_attribute(:released_at, &DateTime.utc_now/0))
      change(set_attribute(:release_retry_at, nil))
    end

    update :note_release_failure do
      description("Records a failed release, when it may be tried again and why it failed.")
      accept([:release_attempts, :release_retry_at, :release_failure])
    end

    update :expire_release_retry do
      description("Makes a pending release retry due now; for tests and operators.")
      require_atomic?(false)

      change(Lagrange.Hosting.Changes.ExpireReleaseRetry)
    end
  end

  identities do
    identity(:holder, [:holder_ref], all_tenants?: true)
  end
end
