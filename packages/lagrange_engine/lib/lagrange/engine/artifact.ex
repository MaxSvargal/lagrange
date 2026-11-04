defmodule Lagrange.Engine.Artifact do
  @moduledoc """
  One output a stage or gate produced, of a type its pipeline declares
  (`engine/FR-401`, `engine/FR-402`). The row is an envelope: what a type
  means is the pipeline's, never a column here.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  alias Lagrange.Engine.Run

  postgres do
    table("engine_artifacts")

    custom_indexes do
      index(["run_id", "type", "id DESC"],
        name: "engine_artifacts_run_id_type_id_index",
        all_tenants?: true
      )

      index(["tenant_id", "key", "id DESC"],
        name: "engine_artifacts_by_key",
        where: "key IS NOT NULL AND forgotten_at IS NULL",
        all_tenants?: true
      )
    end

    custom_statements do
      statement :content_compression do
        up("ALTER TABLE engine_artifacts ALTER COLUMN content SET COMPRESSION lz4")
        down("ALTER TABLE engine_artifacts ALTER COLUMN content SET COMPRESSION DEFAULT")
      end
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if(
        {Lagrange.Scope.Checks.OwnsParent, parent: Run, attribute: :run_id, two_sided?: false}
      )
    end

    policy action(:forget) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
    from(:run)
    removed_with(:run)
  end

  attributes do
    attribute :tenant_id, :uuid do
      writable?(false)
      allow_nil?(false)
      public?(true)
    end

    uuid_v7_primary_key(:id)

    attribute :type, Lagrange.Engine.ArtifactType do
      allow_nil?(false)
      public?(true)
    end

    attribute :storage, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:inline, :object, :record])
    end

    attribute(:content, :map, public?: true)
    attribute(:ref, :string, public?: true)
    attribute(:media_type, :string, public?: true)
    attribute(:byte_size, :integer, public?: true)

    attribute :digest, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute(:key, :string, public?: true)
    attribute(:reused_from_id, :uuid, public?: true)
    attribute(:forgotten_at, :utc_datetime_usec, public?: true)

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :run, Run do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :stage, Lagrange.Engine.Stage do
      allow_nil?(true)
      public?(true)
      attribute_writable?(true)
      attribute_type(:uuid)
    end
  end

  actions do
    read :read do
      description("Every artifact the caller's tenant can see.")
      primary?(true)
    end

    read :for_run do
      description("Every artifact of one run, oldest first.")
      argument(:run_id, :uuid, allow_nil?: false)
      filter(expr(run_id == ^arg(:run_id)))
      prepare(build(sort: [id: :asc]))
    end

    read :for_stage do
      description("Every artifact one stage produced, oldest first.")
      argument(:stage_id, :uuid, allow_nil?: false)
      filter(expr(stage_id == ^arg(:stage_id)))
      prepare(build(sort: [id: :asc]))
    end

    read :latest do
      description("The newest artifact of one type in a run.")
      get?(true)
      argument(:run_id, :uuid, allow_nil?: false)
      argument(:type, Lagrange.Engine.ArtifactType, allow_nil?: false)
      filter(expr(run_id == ^arg(:run_id) and type == ^arg(:type)))
      prepare(build(sort: [id: :desc], limit: 1))
    end

    read :for_key do
      description("""
      The artifacts recorded under one key and not forgotten, newest first
      (`agents/FR-407`).
      """)

      argument(:key, :string, allow_nil?: false)
      filter(expr(key == ^arg(:key) and is_nil(forgotten_at)))
      prepare(build(sort: [id: :desc]))
    end

    update :forget do
      description("""
      Takes the artifact, and every reuse of it, out of reuse
      (`agents/FR-408`). The rows stay.
      """)

      accept([])
      require_atomic?(false)
      change(set_attribute(:forgotten_at, &Lagrange.Engine.Clock.now/0))
      change(Lagrange.Engine.Changes.ForgetReuses)
    end

    create :record do
      description("""
      Records one artifact, or replaces the one the same stage recorded for
      the same type.
      """)

      accept([
        :run_id,
        :stage_id,
        :type,
        :storage,
        :content,
        :ref,
        :media_type,
        :byte_size,
        :digest
      ])

      argument(:key, :string, allow_nil?: true)
      argument(:reused_from_id, :uuid, allow_nil?: true)
      change(set_attribute(:key, arg(:key)))
      change(set_attribute(:reused_from_id, arg(:reused_from_id)))

      upsert?(true)
      upsert_identity(:one_per_stage)

      upsert_fields([
        :storage,
        :content,
        :ref,
        :media_type,
        :byte_size,
        :digest,
        :key,
        :reused_from_id
      ])
    end
  end

  identities do
    identity(:one_per_stage, [:stage_id, :type], all_tenants?: true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    global?(true)
  end
end
