defmodule Mix.Tasks.Gatehouse.CompileConnected do
  @shortdoc "Reports compile-connected edges past their baseline"
  @moduledoc """
  The compile-connected edges of each project against the
  `compile_connected:` baseline (`platform/FR-064`), from the repository
  root:

      mix gatehouse.compile_connected                         # reports, exits 0
      mix gatehouse.compile_connected --write                 # drops gone edges
      mix gatehouse.compile_connected --write --allow-raise   # accepts new ones
  """
  use Boundary, classify_to: Gatehouse
  use Mix.Task

  alias Gatehouse.CompileConnected

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("compile")
    root = Gatehouse.Config.root()
    path = Path.join(root, CompileConnected.baseline(root))

    accepted =
      case File.read(path) do
        {:ok, text} -> CompileConnected.read(text)
        {:error, _} -> %{}
      end

    measured = CompileConnected.measure(root)

    cond do
      "--write" in argv and "--allow-raise" in argv ->
        File.write!(path, CompileConnected.render(measured))

      "--write" in argv ->
        kept =
          Map.new(accepted, fn {project, edges} ->
            {project, edges -- (edges -- Map.get(measured, project, []))}
          end)

        File.write!(path, CompileConnected.render(kept))

      true ->
        case CompileConnected.findings(root, accepted, measured) do
          [] ->
            count = measured |> Map.values() |> Enum.map(&length/1) |> Enum.sum()
            Mix.shell().info("compile_connected: #{count} edges within the baseline")

          findings ->
            Enum.each(findings, &Mix.shell().info("reported: " <> &1))
            Gatehouse.Gates.reported(findings)
        end
    end
  end
end
