defmodule Gatehouse.GateAlias do
  @moduledoc """
  A product's own gate alias that records its pass when every step passed
  (`testing/FR-1227`). A project's `mix.exs` loads this file before its
  dependencies compile and wraps the alias:

      Code.require_file("deps/gatehouse/priv/mix/gate_alias.exs", __DIR__)
      # in aliases/0:
      prepush: Gatehouse.GateAlias.wrap(:prepush, ["compile", "test"])

  Mix stops an alias at its first failing step, so the appended
  `gatehouse.passed.record GATE` runs only after the steps before it passed.
  Appending that step by hand is the same alias.
  """

  @doc "`steps` followed by the step that records a pass of `gate`."
  @spec wrap(atom() | String.t(), [String.t() | (list() -> term())] | String.t()) ::
          [String.t() | (list() -> term())]
  def wrap(gate, steps), do: List.wrap(steps) ++ ["gatehouse.passed.record #{gate}"]
end
