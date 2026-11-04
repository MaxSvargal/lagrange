defmodule Mix.Tasks.Gatehouse.CompileConnected do
  @shortdoc "Reports compile-connected edges past their baseline"
  @moduledoc """
  The compile-connected edges of each project against the
  `compile_connected:` baseline (`platform/FR-064`), from the repository
  root:

      mix gatehouse.compile_connected                         # reports; a gone edge fails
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

    text = if File.regular?(path), do: File.read!(path), else: ""
    accepted = CompileConnected.read(text)
    measured = CompileConnected.measure(root)
    {stale, kept} = CompileConnected.stale(text, measured)

    cond do
      "--write" in argv and "--allow-raise" in argv ->
        File.write!(path, CompileConnected.render(measured))

      "--write" in argv ->
        File.write!(path, kept)

      stale != [] ->
        Mix.raise(Enum.join(stale, "\n"))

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
