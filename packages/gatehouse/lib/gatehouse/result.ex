defmodule Gatehouse.Result do
  @moduledoc "One step's outcome: `:ok`, `:earlier` (passed in an earlier run), `:failed`, `:unaffected` (the diff cannot affect it) or `:blocked` (a prerequisite failed)."
  defstruct [:step, :status, seconds: 0.0, message: nil, blocked_by: []]

  @type t :: %__MODULE__{
          step: Gatehouse.Step.t(),
          status: :ok | :earlier | :failed | :unaffected | :blocked,
          seconds: float(),
          message: String.t() | nil,
          blocked_by: [String.t()]
        }
end
