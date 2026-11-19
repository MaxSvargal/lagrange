defmodule Mix.Tasks.Gatehouse.Openspec.GraphCheck do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Reads a change against the living specs and every open change"
  @moduledoc """
  Reports each finding of `Gatehouse.OpenSpec.GraphCheck` for one change
  (`verification/FR-1343`): its kind, the ids and changes it names, and
  whether it blocks approval. Exits 0 when no finding blocks, else 1.
  `--json` prints the same report as one JSON document.

      mix gatehouse.openspec.graph_check <change> [--json]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.GraphCheck

  @impl Mix.Task
  def run(argv) do
    case OptionParser.parse(argv, strict: [json: :boolean]) do
      {opts, [id], []} ->
        case GraphCheck.run(Gatehouse.Config.root(), id) do
          {:ok, report} ->
            Mix.shell().info(
              if opts[:json], do: JSON.encode!(report), else: GraphCheck.render(report)
            )

            if GraphCheck.blocking?(report), do: exit({:shutdown, 1})

          {:error, reason} ->
            Mix.raise(reason)
        end

      _ ->
        Mix.raise("usage: mix gatehouse.openspec.graph_check <change> [--json]")
    end
  end
end
