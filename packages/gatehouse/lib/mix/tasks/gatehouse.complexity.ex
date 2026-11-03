defmodule Mix.Tasks.Gatehouse.Complexity do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Reports each package measure above its complexity.ceiling row"
  @moduledoc """
  Reports each package measure above its row in the package's
  `complexity.ceiling` (`testing/FR-299`); it never fails.

      mix gatehouse.complexity
      mix gatehouse.complexity --write   # lower each row to its measure, add missing rows
  """
  use Mix.Task

  alias Gatehouse.Complexity

  @impl Mix.Task
  def run(argv) do
    root = Gatehouse.Config.root()

    for path <- if("--write" in argv, do: Complexity.write(root), else: []),
        do: Mix.shell().info("complexity: wrote #{path}")

    case Gatehouse.Gates.run_check(Complexity, root) do
      {:ok, ""} ->
        Mix.shell().info("complexity: every measure is within its ceiling")

      {:ok, text} ->
        Mix.shell().info([:yellow, "complexity: reported\n", text])
        {:warned, text}
    end
  end
end
