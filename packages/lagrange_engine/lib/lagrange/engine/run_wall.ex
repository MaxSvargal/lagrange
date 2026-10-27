defmodule Lagrange.Engine.RunWall do
  @moduledoc """
  A wall a run hit (`agents/FR-291`):
  a point where the run stopped making progress, or where the person showed
  that it had. Recorded by rule, never by a model, and only through
  `Lagrange.Engine.Walls.record/1`.

  ## At most one row per stage and code

  `one_wall_per_stage_and_code` is `(run_id, stage_id, code)` with
  `nils_distinct?: false` (NULLS NOT DISTINCT), so a wall with no stage is one
  row per run and code. Meeting the condition again counts in
  `detail["count"]` instead of adding a row.

  ## Not a transcript event

  A wall is a judgment about a run, not output of it: the refusal of late
  writes to a terminated run does not apply, and `rerun_after_end` is
  recorded against a run that already ended.
  """
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  alias Lagrange.Engine.Run

  @kinds [:progress, :invariant, :verification]

  @doc "The kinds a wall can be."
  @spec kinds() :: [atom()]
  def kinds, do: @kinds

  postgres do
    table("engine_run_walls")

    custom_indexes do
      index([:stage_id], name: "engine_run_walls_stage_id_index")

      # The period reads (`agents/FR-292`) select walls by when they were
      # detected.
      index([:detected_at])
      index([:kind, :detected_at], name: "engine_run_walls_kind_detected_at_index", concurrently: true)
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

    policy action_type(:update) do
      authorize_if(expr(run.tenant_id == ^context(:tenant_id)))
    end

    # The platform's figures are for the platform admin, whom the bypass
    # lets through.
    policy action(:wall_performance) do
      forbid_if(always())
    end
  end

  # Isolated through the run, as `Stage` and `RunEvent` are.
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

    # Stable: a code is never renamed or reused (`Lagrange.Engine.Walls`).
    attribute :code, :atom do
      allow_nil?(false)
      public?(true)
    end

    # The facts that met the condition, and `"count"`.
    attribute :detail, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :detected_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :kind, :atom do
      allow_nil?(false)
      public?(true)
      default(:progress)
      constraints(one_of: @kinds)
    end

    # When the engine repaired an `:invariant` wall.
    attribute(:repaired_at, :utc_datetime_usec, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :run, Run do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    # Nil for a wall of the run as a whole.
    belongs_to :stage, Lagrange.Engine.Stage do
      allow_nil?(true)
      public?(true)
      attribute_writable?(true)
      attribute_type(:uuid)
    end
  end

  actions do
    read :read do
      description("Every wall the caller's tenant can see.")
      primary?(true)
    end

    create :record do
      description("""
      Records a wall, or finds the one already recorded for the same run,
      stage and code. `Lagrange.Engine.Walls.record/1` counts a repeat.
      """)

      accept([:run_id, :stage_id, :code, :detail, :kind, :repaired_at])
      change(set_new_attribute(:detected_at, &Lagrange.Engine.Clock.now/0))

      upsert?(true)
      upsert_identity(:one_wall_per_stage_and_code)
      # Nothing replaced: the first detection's facts and time stand, and the
      # repeat is counted by `:count_again`.
      upsert_fields([])
    end

    update :count_again do
      description("""
      Counts one more time the wall's condition was met.
      """)

      # ⚠️ Not atomic: `Ash.Type.Map` takes no atomic expression. Two repeats
      # racing on one wall can count once; a wall is a signal, and its first
      # detection and facts are what stand.
      require_atomic?(false)

      # A repair made on this detection: the invariant engine's.
      accept([:repaired_at])

      change(fn changeset, _context ->
        detail = changeset.data.detail || %{}
        count = if is_integer(detail["count"]), do: detail["count"], else: 1

        Ash.Changeset.force_change_attribute(
          changeset,
          :detail,
          Map.put(detail, "count", count + 1)
        )
      end)
    end

    read :for_run do
      description("Every wall of one run, in the order they were detected.")

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(run_id == ^arg(:run_id)))
      prepare(build(sort: [detected_at: :asc, inserted_at: :asc]))
    end

    action :wall_performance, {:array, :map} do
      description("""
      Per role and wall code, the walls detected in `[from, to)`, and the
      count of distinct stages that hit them. See `Lagrange.Engine.Performance`.
      """)

      argument(:from, :utc_datetime_usec, allow_nil?: false)
      argument(:to, :utc_datetime_usec, allow_nil?: false)
      argument(:include_replays, :boolean, allow_nil?: false, default: false)

      run(Lagrange.Engine.Performance.Walls)
    end
  end

  identities do
    identity(:one_wall_per_stage_and_code, [:run_id, :stage_id, :code], nils_distinct?: false)
  end
end
