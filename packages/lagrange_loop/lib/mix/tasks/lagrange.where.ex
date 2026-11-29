defmodule Mix.Tasks.Lagrange.Where do
  use Boundary, classify_to: Lagrange.Loop

  @shortdoc "Prints where a module, function, file or requirement id lives, with callers and tests"
  @moduledoc """
  A bounded answer from the code index (`coding-loop/FR-1874`,
  `Lagrange.Loop.CodeIndex`), instead of a grep over the tree:

      mix lagrange.where QUERY

  QUERY is a module (`Lagrange.Loop.Git`), `Module.function[/arity]`, a
  file path, a requirement or scenario id (`coding-loop/FR-1660/S1`) or a bare
  function name. The index is kept under `_build/` and brought up to date
  on each call; it is never committed.
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    IO.puts(
      Lagrange.Loop.CodeIndex.where(
        Lagrange.Loop.CodeIndex.build(File.cwd!()),
        Enum.join(args, " ")
      )
    )
  end
end
