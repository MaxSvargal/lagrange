defmodule Mix.Tasks.Gatehouse.Openspec.Bytes do
  @shortdoc "Fails when a living spec is over its byte ceiling or has no row"
  @moduledoc """
  Fails when a living `spec.md` is larger than its row in the `bytes:`
  ceiling of `openspec:`, or has no row (`verification/FR-071`).

      mix gatehouse.openspec.bytes
      mix gatehouse.openspec.bytes --write   # lower each row to its spec's size
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.SpecBytes

  @impl Mix.Task
  def run(argv) do
    root = Gatehouse.Config.root()
    if "--write" in argv, do: SpecBytes.write(root)

    case SpecBytes.findings(root) do
      [] ->
        Mix.shell().info("spec bytes: every spec is within its ceiling")

      found ->
        Mix.raise(
          "spec bytes:\n" <>
            Enum.map_join(found, "\n", &("  " <> Gatehouse.Finding.describe(&1))) <>
            "\nFix: shorten the spec, or add or raise its row in the same commit when the change means it"
        )
    end
  end
end
