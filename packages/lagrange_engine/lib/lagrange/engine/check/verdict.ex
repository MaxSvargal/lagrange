defmodule Lagrange.Engine.Check.Verdict do
  @moduledoc """
  One check's answer for one stage, as the engine records and routes it
  (`agents/FR-410`). A verdict not run carries the `reason`; the others carry
  the `report`.
  """
  @moduledoc tier: :internal
  defstruct [
    :check,
    :verdict,
    :artifact_id,
    :duration_ms,
    :reason,
    blocking: true,
    report: nil
  ]

  @type kind :: :passed | :failed | :not_run

  @type t :: %__MODULE__{
          check: atom(),
          verdict: kind(),
          blocking: boolean(),
          artifact_id: term(),
          duration_ms: non_neg_integer() | nil,
          report: term(),
          reason: term()
        }

  @doc "The verdict in the shape a check's callbacks take."
  @spec to_tuple(t()) :: Lagrange.Engine.Check.verdict()
  def to_tuple(%__MODULE__{verdict: :not_run, reason: reason, report: report}),
    do: {:not_run, if(is_nil(reason), do: report, else: reason)}

  def to_tuple(%__MODULE__{verdict: verdict, report: report}), do: {verdict, report}
end
