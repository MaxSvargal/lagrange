# The race test's resource and its domain, compiled with the support files:
# an Ash resource defined in a test file derives `Inspect` after protocols
# are consolidated, and that warns.
defmodule Lagrange.Engine.Test.DeriveRaces.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered?(true)
  end
end

defmodule Lagrange.Engine.Test.DeriveRaces.Experiment do
  @moduledoc """
  Promoted out of the archived change derive-races-and-declare-test-state.

  An eval experiment's row seen through two actions: `:pause`, guarded by
  `RequireState`, and `:pause_unguarded`, the same write with the guard removed.
  """
  use Ash.Resource,
    domain: Lagrange.Engine.Test.DeriveRaces.Domain,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("engine_eval_experiments")
    repo(Lagrange.Platform.TestRepo)
  end

  attributes do
    uuid_v7_primary_key(:id)
    attribute(:status, :atom, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read])

    update :pause do
      require_atomic?(false)
      change({Lagrange.Resource.Changes.RequireState, state: :running})
      change(set_attribute(:status, :paused))
    end

    update :pause_unguarded do
      require_atomic?(false)
      change(set_attribute(:status, :paused))
    end
  end
end
