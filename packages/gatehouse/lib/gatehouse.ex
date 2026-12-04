defmodule Gatehouse do
  use Lagrange.Boundary, check: [in: false, out: false]

  @moduledoc """
  Gates for a Mix project. A project lists its steps in `.gatehouse.exs`
  (`Gatehouse.Config`) and runs them with `mix gatehouse.run <gate>`.
  """
end
