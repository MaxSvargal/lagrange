defmodule Mix.Tasks.Gatehouse.Boundary.Adopt do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Puts every module of a Mix project in a boundary"

  @moduledoc """
  Enables the boundary compiler in the Mix project at `dir` and declares a
  boundary for each module it reports, then compiles again in dev and test
  (`verification/FR-092`). See `Gatehouse.BoundaryAdopt`.

      mix gatehouse.boundary.adopt <dir> [--dry-run] [--via HOST] [--wrapper Module]

  `--dry-run` prints the plan and leaves the tree as it was. `--via` compiles
  the project as a dependency of the project at `HOST`, for a path dependency
  that does not compile on its own. `--wrapper` names the module that applies
  `Ash.Domain` and `Boundary` together (`use Wrapper, ash: [...], boundary:
  [...]`); it defaults to the first module of the `boundary: [uses:]` setting
  other than `Boundary`. Exits 1 when a module is still in no boundary.
  """
  use Mix.Task

  alias Gatehouse.BoundaryAdopt

  @usage "usage: mix gatehouse.boundary.adopt <dir> [--dry-run] [--via HOST] [--wrapper Module]"

  @impl Mix.Task
  def run(argv) do
    case OptionParser.parse(argv, strict: [dry_run: :boolean, via: :string, wrapper: :string]) do
      {opts, [dir], []} ->
        wrapper =
          opts[:wrapper] ||
            Enum.find(Gatehouse.BoundaryOptOuts.settings()[:uses], &(&1 != "Boundary"))

        case BoundaryAdopt.run(dir, Keyword.put(opts, :wrapper, wrapper)) do
          {:ok, result} ->
            Mix.shell().info(BoundaryAdopt.render(result))
            if result.remaining != [] and not result.dry_run, do: exit({:shutdown, 1})

          {:error, output} ->
            Mix.raise(output)
        end

      _other ->
        Mix.raise(@usage)
    end
  end
end
