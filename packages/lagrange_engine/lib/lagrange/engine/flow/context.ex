defmodule Lagrange.Engine.Flow.Context do
  @moduledoc """
  What a step body is given beside the state (`agents/FR-461`): its run,
  step, attempt and map item, the run's scope, and the engine clock's `now`
  and the stage's `started_at`.
  """
  @moduledoc tier: :public
  defstruct [:run_id, :step, :item, :scope, :now, :started_at, attempt: 1]

  @type t :: %__MODULE__{
          run_id: String.t(),
          step: atom(),
          attempt: pos_integer(),
          item: non_neg_integer() | nil,
          scope: term(),
          now: DateTime.t(),
          started_at: DateTime.t()
        }
end
