defmodule Gatehouse.Gate do
  @moduledoc """
  A project's gates as a module, named under `gates:` in `.gatehouse.exs`.
  `steps/1` returns a gate's steps in run order. The optional callbacks:
  `wrap/2` runs around a whole gate run, `fixes/1` makes the project's own
  repairs before `mix gatehouse.fix` runs the steps' fixes, and `tables/0`
  lists the sections of the generated table.
  """
  @moduledoc tier: :extension

  @type table :: {gate :: atom(), :steps | :checks, title :: String.t()}

  @callback steps(gate :: atom()) :: [Gatehouse.Step.t()]
  @callback wrap(gate :: atom(), run :: (-> [Gatehouse.Result.t()])) :: [Gatehouse.Result.t()]
  @callback fixes(argv :: [String.t()]) :: term()
  @callback tables() :: [table()]

  @optional_callbacks wrap: 2, fixes: 1, tables: 0
end
