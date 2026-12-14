defmodule Gatehouse.Result do
  @moduledoc "One step's outcome: `:ok`, `:earlier` (passed in an earlier run on this tree, `message` the warning it recorded), `:cached` (a pass recorded under its input key, `key` that key and `message` the warning, `kind: :key`, `testing/FR-1343`), `:failed`, `:warned` (found a problem and does not block), `:skipped` (did not look, `message` the reason), `:unaffected` (the diff cannot affect it), `:blocked` (a prerequisite failed) or `:environment` (the machine, not the code: `kind` is `:disk`, `:read_only`, `:docker`, `:deps` (a dependency or build the checkout lacks), `:heavy_run` (a prepush whose wait for its seat ran out), `:tool` (an executable a step needs is not on `PATH`, `testing/FR-1106`) or `:overload` (a step that failed over its seat's load ceiling and passed when rerun on a seat under it, which lets its gate pass, `testing/FR-1349`), `:load_red` (a step that failed on timeouts alone over the core budget and passed when rerun, which lets its gate pass) or `:load_red_again` (the same red again, the gate's verdict `load-red`, `testing/FR-1479`); a blocked step carries `kind: :environment` when its prerequisite did, and `kind: :cheap_red` when a red in the prepush cheap stage stopped it or kept it from starting, `testing/FR-1308`); `peak` the most bytes its processes held at once; `stats` the fields a step adds to its `gate_step` event (a test step's CPU over wall, `testing/FR-1242`); `owner` who clears a red, `:person` when the step's fix is a person's command (`gates/FR-035`); `argv` the arguments the step ran with, for a run alone (`gates/FR-024`)."
  defstruct [
    :step,
    :status,
    :kind,
    seconds: 0.0,
    peak: 0,
    message: nil,
    key: nil,
    blocked_by: [],
    stats: %{},
    owner: :agent,
    argv: nil
  ]

  @type t :: %__MODULE__{
          step: Gatehouse.Step.t(),
          status:
            :ok
            | :earlier
            | :cached
            | :failed
            | :warned
            | :skipped
            | :unaffected
            | :blocked
            | :environment,
          kind:
            :disk
            | :read_only
            | :docker
            | :deps
            | :heavy_run
            | :overload
            | :load_red
            | :load_red_again
            | :tool
            | :environment
            | :key
            | :cheap_red
            | nil,
          seconds: float(),
          peak: non_neg_integer(),
          message: String.t() | nil,
          key: String.t() | nil,
          blocked_by: [String.t()],
          stats: %{optional(String.t()) => term()},
          owner: :agent | :person,
          argv: [String.t()] | nil
        }
end
