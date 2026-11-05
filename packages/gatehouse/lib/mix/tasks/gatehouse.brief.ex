defmodule Mix.Tasks.Gatehouse.Brief do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints what an agent needs to edit one context, from its declarations"
  @moduledoc """
  Prints a context's layer, rank, callees, exports, Ash domains and
  resources, the requirements naming its modules, its test command and the
  `precommit` steps on its files (`verification/FR-047`), read through
  `Gatehouse.Brief` from the `brief:` section of `.gatehouse.exs`. Writes no
  file.

      mix gatehouse.brief Webhooks
      mix gatehouse.brief Shop.Webhooks --json
      mix gatehouse.brief --gates       # the gate table
      mix gatehouse.brief --codemap     # the codemap's package and context tables
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("compile")
    Gatehouse.Brief.main(argv)
  end
end
