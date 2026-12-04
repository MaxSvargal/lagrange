defmodule Lagrange.Hosting.Beam.WorkspaceHome do
  @moduledoc """
  The gateway whose disk holds a workspace (`sandbox/FR-1558`).

  `workspace` is the storage path key `Lagrange.Storage.Filesystem` derives
  from tenant and project. No row means the platform host's gateway. A home
  outlives the placements on it; `:moving` marks a move in progress
  (`sandbox/FR-1561`).
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("hosting_beam_workspace_homes")

    references do
      reference(:gateway, on_delete: :restrict)
    end
  end

  policies do
    policy always() do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "platform placement state, like Placement and Gateway: read for every " <>
        "tenant's workspace before a sandbox is placed, and every action is " <>
        "forbidden to every tenant actor -- reached only by the platform actor " <>
        "and operators through OperatorAccess"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :workspace, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:home)
      constraints(one_of: [:home, :moving])
    end

    attribute(:moved_at, :utc_datetime_usec, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :gateway, Lagrange.Hosting.Beam.Gateway do
      allow_nil?(false)
      public?(true)
    end
  end

  identities do
    identity(:one_home_per_workspace, [:workspace])
  end

  actions do
    destroy :destroy do
      primary?(true)
      description("Forgets a workspace's recorded home.")
    end

    read :read do
      primary?(true)
      description("Every recorded workspace home. Platform-only.")
    end

    read :for_workspace do
      description("The home of one workspace, or none when it lives on the platform host.")
      argument(:workspace, :string, allow_nil?: false)
      get?(true)
      filter(expr(workspace == ^arg(:workspace)))
    end

    create :claim do
      description("""
      Records the gateway a workspace lives on. The identity on `workspace`
      refuses a second home for the same workspace (`sandbox/FR-1558/S3`).
      """)

      accept([:workspace, :gateway_id])
      change(set_attribute(:state, :home))
    end

    update :begin_move do
      description("Marks the workspace as moving; a start waits until the move ends.")
      accept([])
      require_atomic?(false)

      validate(attribute_equals(:state, :home),
        message: "the workspace is already moving"
      )

      change(set_attribute(:state, :moving))
    end

    update :finish_move do
      description("Records the verified copy's gateway as the home and ends the move.")
      accept([])
      require_atomic?(false)
      argument(:to_gateway_id, :uuid, allow_nil?: false)

      change(fn changeset, _context ->
        Ash.Changeset.force_change_attribute(
          changeset,
          :gateway_id,
          Ash.Changeset.get_argument(changeset, :to_gateway_id)
        )
      end)

      change(set_attribute(:state, :home))
      change(set_attribute(:moved_at, &DateTime.utc_now/0))
    end

    update :abort_move do
      description("Ends a failed move; the old gateway stays the home.")
      accept([])
      change(set_attribute(:state, :home))
    end
  end
end
