defmodule Mix.Tasks.Gatehouse.Base do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints the base ref the diff checks compare against, and where it came from"
  @moduledoc """
  Prints the base `Gatehouse.Base.resolve/1` gives (`testing/FR-1216`): the
  `--base` flag of a run, else `GATEHOUSE_BASE`, else the `base:` setting of
  `.gatehouse.exs`, else `main`. A hook asks this instead of reading a
  variable of its own, so a stale environment cannot move the base.

      mix gatehouse.base            # base: main (from .gatehouse.exs)
      mix gatehouse.base --ref      # main
      mix gatehouse.base --source   # .gatehouse.exs
  """

  use Mix.Task

  alias Gatehouse.Base

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("compile")
    root = Gatehouse.Config.root()
    {ref, source} = Base.resolve(root)

    case argv do
      [] -> Mix.shell().info(Base.describe(root))
      ["--ref"] -> Mix.shell().info(ref)
      ["--source"] -> Mix.shell().info(Base.source_label(source))
      _ -> Mix.raise("usage: mix gatehouse.base [--ref|--source]")
    end
  end
end
