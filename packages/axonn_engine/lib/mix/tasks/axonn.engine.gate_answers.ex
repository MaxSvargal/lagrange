defmodule Mix.Tasks.Axonn.Engine.GateAnswers do
  use Boundary, classify_to: Axonn.Engine
  @shortdoc "Checks that tests answer gates with declared actions"

  @moduledoc """
  Names each literal answer a test gives a gate that the bound pipeline does
  not declare, and each raw `Gates.decide` call in test code
  (`testing/FR-034`), over the given test files or every test file:

      mix axonn.engine.gate_answers [FILE...]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    case Axonn.Engine.GateAnswers.main(argv) do
      [] -> Mix.shell().info("gate_answers: clean")
      findings -> Mix.raise("gate answers report:\n" <> Enum.join(findings, "\n"))
    end
  end
end
