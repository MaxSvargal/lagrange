defmodule Lagrange.Engine.RunCursor do
  @moduledoc """
  A run's event counter (`agents/FR-434/S1`, `agents/FR-434/S2`), advanced by
  `Lagrange.Engine.Changes.EmitRunEvent` so allocating a `seq` locks this row and
  never the run's.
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
    table("engine_run_cursors")

    references do
      reference(:run, on_delete: :delete)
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

    attribute :last_event_seq, :integer do
      allow_nil?(false)
      public?(true)
      default(1)
      constraints(min: 1)
    end
  end

  relationships do
    belongs_to :run, Run do
      primary_key?(true)
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      description("Every run counter the caller's tenant can see.")
      primary?(true)
    end

    create :advance do
      description("""
      Adds one to the run's counter, starting it at 1 when there is none, and
      returns it.
      """)

      accept([:run_id])

      upsert?(true)
      upsert_fields([])
      change(atomic_update(:last_event_seq, expr(last_event_seq + 1)))
    end
  end
end
