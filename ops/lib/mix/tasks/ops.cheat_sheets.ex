defmodule Mix.Tasks.Ops.CheatSheets do
  @shortdoc "Writes or checks each package Spark extension's DSL reference"
  @moduledoc """
  The DSL reference of every Spark extension a package compiles
  (`platform/FR-063`), from the repository root:

      mix ops.cheat_sheets           # writes each reference
      mix ops.cheat_sheets --check   # fails naming each stale one
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("compile")
    pairs = Ops.CheatSheets.extensions(File.cwd!())

    if "--check" in argv do
      case Ops.CheatSheets.problems(pairs) do
        [] -> Mix.shell().info("cheat_sheets: #{length(pairs)} references match")
        problems -> Mix.raise(Enum.join(problems, "\n"))
      end
    else
      Ops.CheatSheets.write(pairs)
      Mix.shell().info("cheat_sheets: wrote #{length(pairs)} references")
    end
  end
end
