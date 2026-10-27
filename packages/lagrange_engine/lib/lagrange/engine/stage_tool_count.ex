defmodule Lagrange.Engine.StageToolCount do
  @moduledoc """
  How many times one stage called one tool (`agents/FR-292/S4`), added to with
  each invocation's account by `Lagrange.Engine.Changes.RecordInvocation`. The
  performance report's tools most called read these rows, not events.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  alias Lagrange.Engine.Run

  postgres do
    table("engine_stage_tool_counts")

    custom_indexes do
      index([:run_id], name: "engine_stage_tool_counts_run_id_index")
    end
  end

  policies do
    # The platform-admin bypass is prepended by `Lagrange.Resource.OperatorAccess`.
    policy action_type(:read) do
      authorize_if(expr(run.tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if(
        {Lagrange.Scope.Checks.OwnsParent,
         parent: Lagrange.Engine.Run, attribute: :run_id, two_sided?: false}
      )
    end
  end

  # Isolated through the run, as `Stage` and `RunWall` are.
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
    end

    uuid_v7_primary_key(:id)

    attribute :tool, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :calls, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end
  end

  relationships do
    belongs_to :run, Run do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :stage, Lagrange.Engine.Stage do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
      attribute_type(:uuid)
    end
  end

  actions do
    read :read do
      description("Every stage's tool counts the caller's tenant can see.")
      primary?(true)
    end

    create :record do
      description("""
      Adds `calls` to the stage's count for `tool`, starting it when there is
      none.
      """)

      accept([:run_id, :stage_id, :tool, :calls])

      upsert?(true)
      upsert_identity(:one_count_per_stage_and_tool)
      upsert_fields([])
      change(atomic_update(:calls, expr(calls + ^atomic_ref(:calls))))
    end
  end

  identities do
    identity(:one_count_per_stage_and_tool, [:stage_id, :tool])
  end
end
