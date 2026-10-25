defmodule Mix.Tasks.Gatehouse.Mutate do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Mutates the clauses a diff touches"
  @moduledoc """
  Mutates the clauses the diff touches, or the module, file or function named,
  and runs the tests that cover each mutant. See `Gatehouse.Mutation.CLI` for
  the flags; the configured recorder takes `--record`, `--accept` and
  `--to-task`.

      mix gatehouse.mutate [--base REF] [--module M] [--file PATH] [--function M.f/n]
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Gatehouse.Mutation.CLI.main(args)
end
