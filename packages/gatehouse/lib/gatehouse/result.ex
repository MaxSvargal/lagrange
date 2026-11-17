defmodule Gatehouse.Result do
  @moduledoc "One step's outcome: `:ok`, `:earlier` (passed in an earlier run, `message` the warning it recorded, `kind: :key` when on its content key, `testing/FR-1186`), `:failed`, `:warned` (found a problem and does not block), `:skipped` (did not look, `message` the reason), `:unaffected` (the diff cannot affect it), `:blocked` (a prerequisite failed) or `:environment` (the machine, not the code: `kind` is `:disk`, `:read_only`, `:docker` `:heavy_run` (a prepush whose wait for its seat ran out) or `:overload` (a step that failed over its seat's load ceiling and passed when rerun on a seat under it, which lets its gate pass, `testing/FR-1349`); a blocked step carries `kind: :environment` when its prerequisite did, and `kind: :cheap_red` when a red in the prepush cheap stage stopped it or kept it from starting, `testing/FR-1308`); `peak` the most bytes its processes held at once; `stats` the fields a step adds to its `gate_step` event (a test step's CPU over wall, `testing/FR-1242`)."
  defstruct [
    :step,
    :status,
    :kind,
    seconds: 0.0,
    peak: 0,
    message: nil,
    blocked_by: [],
    stats: %{}
  ]

  @type t :: %__MODULE__{
          step: Gatehouse.Step.t(),
          status:
            :ok | :earlier | :failed | :warned | :skipped | :unaffected | :blocked | :environment,
          kind:
            :disk
            | :read_only
            | :docker
            | :heavy_run
            | :overload
            | :environment
            | :key
            | :cheap_red
            | nil,
          seconds: float(),
          peak: non_neg_integer(),
          message: String.t() | nil,
          blocked_by: [String.t()],
          stats: %{optional(String.t()) => term()}
        }
end
