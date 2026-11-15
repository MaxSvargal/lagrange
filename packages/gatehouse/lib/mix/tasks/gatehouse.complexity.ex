defmodule Mix.Tasks.Gatehouse.Complexity do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Reports each package measure above its complexity.ceiling row"
  @moduledoc """
  Reports each package measure above its row in the package's
  `complexity.ceiling` (`testing/FR-299`); it never fails. `--package DIR`
  scopes `--write` to one package (`verification/FR-1146`).

      mix gatehouse.complexity
      mix gatehouse.complexity --write   # lower each row to its measure, add missing rows
      mix gatehouse.complexity --write --package packages/lagrange_billing
  """
  use Mix.Task

  alias Gatehouse.Complexity

  @impl Mix.Task
  def run(argv), do: main(argv, Gatehouse.Config.root())

  @doc false
  def main(argv, root) do
    {opts, _args, _invalid} =
      OptionParser.parse(argv, strict: [write: :boolean, package: :string])

    for path <- written(opts, root), do: Mix.shell().info("complexity: wrote #{path}")

    case Gatehouse.Gates.run_check(Complexity, root) do
      {:ok, ""} ->
        Mix.shell().info("complexity: every measure is within its ceiling")

      {:ok, text} ->
        Mix.shell().info([:yellow, "complexity: reported\n", text])
        {:warned, text}
    end
  end

  defp written(opts, root) do
    case {opts[:write], opts[:package]} do
      {true, nil} ->
        Complexity.write(root)

      {true, dir} ->
        case Complexity.write(root, dir) do
          {:ok, paths} -> paths
          {:error, reason} -> Mix.raise("complexity: " <> reason)
        end

      _ ->
        []
    end
  end
end
