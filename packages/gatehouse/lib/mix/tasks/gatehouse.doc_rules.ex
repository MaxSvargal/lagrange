defmodule Mix.Tasks.Gatehouse.DocRules do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks that each rule in the agent docs cites a check"
  @moduledoc """
  Checks the agent docs against the gate steps, the tracked files, the
  unenforced-rule ceiling and the byte ceilings.

      mix gatehouse.doc_rules
      mix gatehouse.doc_rules --write   # lowers the ceilings to the current counts
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Gatehouse.DocRules.main(args)
end
