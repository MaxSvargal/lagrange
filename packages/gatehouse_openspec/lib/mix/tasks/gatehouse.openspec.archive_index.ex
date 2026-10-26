defmodule Mix.Tasks.Gatehouse.Openspec.ArchiveIndex do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Fails when the change archive's INDEX.tsv is stale"
  @moduledoc """
  Fails when `changes/archive/INDEX.tsv` differs from the archive
  (`verification/FR-075`).

      mix gatehouse.openspec.archive_index
      mix gatehouse.openspec.archive_index --write   # rewrite the index
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.ArchiveIndex

  @impl Mix.Task
  def run(argv) do
    root = Gatehouse.Config.root()
    if "--write" in argv, do: ArchiveIndex.write(root)

    case ArchiveIndex.findings(root) do
      [] ->
        Mix.shell().info("archive index: current")

      found ->
        Mix.raise(
          "archive index:\n" <>
            Enum.map_join(found, "\n", &("  " <> Gatehouse.Finding.describe(&1)))
        )
    end
  end
end
