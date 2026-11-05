defmodule Mix.Tasks.Gatehouse.Openspec.Bytes do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Reports each living spec over its byte ceiling or with no row"
  @moduledoc """
  Reports each living `spec.md` larger than its row in the `bytes:`
  ceiling of `openspec:`, or with no row (`verification/FR-071`), and
  fails on a row naming no living spec (`testing/FR-303`). A report ends
  the step `{:warned, text}` (`testing/FR-932`).

      mix gatehouse.openspec.bytes
      mix gatehouse.openspec.bytes --write   # lower each row to its spec's size
      mix gatehouse.openspec.bytes --reset   # set every row to its spec's size, rounded up
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.SpecBytes

  @impl Mix.Task
  def run(argv) do
    root = Gatehouse.Config.root()
    if "--reset" in argv, do: SpecBytes.reset(root)
    if "--write" in argv, do: SpecBytes.write(root)

    case SpecBytes.findings(root) do
      [] ->
        Mix.shell().info("spec bytes: every spec is within its ceiling")
        :ok

      found ->
        text = Enum.map_join(found, "\n", &("  " <> Gatehouse.Finding.describe(&1)))

        if Enum.any?(found, & &1.blocking),
          do: Mix.raise("spec bytes: stale rows\n" <> text),
          else: report(text)
    end
  end

  defp report(text) do
    Mix.shell().info("spec bytes: reported\n" <> text)
    {:warned, text}
  end
end
