defmodule Mix.Tasks.Gatehouse.Openspec.Bytes do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Reports each living spec over its byte ceiling or with no row"
  @moduledoc """
  Reports each living `spec.md` larger than its row in the `bytes:`
  ceiling of `openspec:`, or with no row (`verification/FR-071`).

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
        Mix.shell().info(
          "spec bytes: reported\n" <>
            Enum.map_join(found, "\n", &("  " <> Gatehouse.Finding.describe(&1)))
        )
    end
  end
end
