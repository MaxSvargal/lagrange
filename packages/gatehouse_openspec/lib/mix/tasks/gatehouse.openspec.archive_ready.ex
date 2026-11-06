defmodule Mix.Tasks.Gatehouse.Openspec.ArchiveReady do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Says whether a change can be archived, and why not"
  @moduledoc """
  Exits 0 when `Gatehouse.OpenSpec.ArchiveReady` finds no reason the change
  cannot be archived (`verification/FR-1073`), else 1 printing each reason.
  `--verify` also runs the task `openspec: [archive_ready: [verify:]]`
  names.

      mix gatehouse.openspec.archive_ready <change> [--verify]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    case OptionParser.parse(argv, strict: [verify: :boolean]) do
      {opts, [id], []} ->
        case Gatehouse.OpenSpec.ArchiveReady.reasons(Gatehouse.Config.root(), id, opts) do
          [] -> Mix.shell().info("#{id}: ready to archive")
          reasons -> Mix.raise("#{id} cannot be archived:\n  - " <> Enum.join(reasons, "\n  - "))
        end

      _ ->
        Mix.raise("usage: mix gatehouse.openspec.archive_ready <change> [--verify]")
    end
  end
end
