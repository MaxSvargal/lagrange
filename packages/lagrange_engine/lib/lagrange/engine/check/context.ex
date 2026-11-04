defmodule Lagrange.Engine.Check.Context do
  @moduledoc """
  What a check is handed besides the artifact it judges: the run, the stage
  (`nil` for a precondition, judged before the stage row exists), the stage's
  `{role, pass}` step, the scope, the recorded artifacts the step's checks judge
  by type (a type never recorded is absent), and this run's earlier
  verdicts of the same check. `run` and `stage` are the engine's rows.
  """
  @moduledoc tier: :public
  defstruct [:run, :stage, :step, :scope, artifacts: %{}, prior: []]

  @type t :: %__MODULE__{
          run: struct() | nil,
          stage: struct() | nil,
          step: {atom(), atom() | nil} | nil,
          scope: term(),
          artifacts: %{atom() => term()},
          prior: [Lagrange.Engine.Check.Verdict.t()]
        }
end
