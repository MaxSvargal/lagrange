defmodule Gatehouse.Result do
  @moduledoc "One step's outcome: `:ok`, `:earlier` (passed in an earlier run, `message` the warning it recorded), `:failed`, `:warned` (found a problem and does not block), `:skipped` (did not look, `message` the reason), `:unaffected` (the diff cannot affect it) or `:blocked` (a prerequisite failed); `peak` the most bytes its processes held at once."
  defstruct [:step, :status, seconds: 0.0, peak: 0, message: nil, blocked_by: []]

  @type t :: %__MODULE__{
          step: Gatehouse.Step.t(),
          status: :ok | :earlier | :failed | :warned | :skipped | :unaffected | :blocked,
          seconds: float(),
          peak: non_neg_integer(),
          message: String.t() | nil,
          blocked_by: [String.t()]
        }
end
