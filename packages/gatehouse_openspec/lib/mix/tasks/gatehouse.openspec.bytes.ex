defmodule Mix.Tasks.Gatehouse.Openspec.Bytes do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Reports each living spec over the spec cap"
  @moduledoc """
  Reports each living `spec.md` larger than the `spec_cap:` of
  `openspec:` (`verification/FR-071`). Without a cap it reads the per-spec
  rows of the `bytes:` ceiling instead: a spec over its row or with none
  is reported (`testing/FR-932`), and a row naming no living spec fails
  (`testing/FR-303`). A report ends the step `{:warned, text}`.

      mix gatehouse.openspec.bytes
      mix gatehouse.openspec.bytes --write   # without a cap: lower each row to its spec's size
      mix gatehouse.openspec.bytes --reset   # without a cap: set every row to its spec's size, rounded up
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
        Mix.shell().info("spec bytes: every spec is within its limit")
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
