defmodule Mix.Tasks.Lagrange.Engine.GateAnswers do
  use Boundary, classify_to: Lagrange.Engine
  @shortdoc "Checks that tests answer gates with declared actions"

  @moduledoc """
  Names each literal answer a test gives a gate that the bound pipeline does
  not declare, and each raw `Gates.decide` call in test code
  (`testing/FR-034`), over the given test files or every test file of the
  projects `--projects` globs (an umbrella's apps by default):

      mix lagrange.engine.gate_answers [--projects GLOB] [FILE...]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, files} = OptionParser.parse!(argv, strict: [projects: :string])
    projects = Keyword.get_lazy(opts, :projects, &projects/0)

    case Lagrange.Engine.GateAnswers.main(files, File.cwd!(), projects) do
      [] -> Mix.shell().info("gate_answers: clean")
      findings -> Mix.raise("gate answers report:\n" <> Enum.join(findings, "\n"))
    end
  end

  defp projects do
    case Mix.Project.config()[:apps_path] do
      nil -> "."
      apps -> Path.join(apps, "*")
    end
  end
end
