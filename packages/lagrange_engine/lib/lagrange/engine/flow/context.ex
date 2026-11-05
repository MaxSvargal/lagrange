defmodule Lagrange.Engine.Flow.Context do
  @moduledoc """
  What a step body is given beside the state (`agents/FR-461`): its run,
  step, attempt and map item, the run's scope, the engine clock's `now`,
  the stage's `started_at`, and the settings the run pinned at admission,
  cast through the flow's schema (`engine/FR-553`).
  """
  @moduledoc tier: :public
  defstruct [:run_id, :step, :item, :scope, :now, :started_at, attempt: 1, settings: %{}]

  @type t :: %__MODULE__{
          run_id: String.t(),
          step: atom(),
          attempt: pos_integer(),
          item: non_neg_integer() | nil,
          scope: term(),
          now: DateTime.t(),
          started_at: DateTime.t(),
          settings: map()
        }
end
