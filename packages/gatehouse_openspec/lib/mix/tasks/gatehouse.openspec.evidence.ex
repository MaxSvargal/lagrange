defmodule Mix.Tasks.Gatehouse.Openspec.Evidence do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Replaces dated incident paragraphs in the living specs with an Evidence: line"
  @moduledoc """
  Rewrites each living spec as `Gatehouse.OpenSpec.Evidence` says
  (`verification/FR-1071`) and names the dated paragraphs no archived delta
  holds. `--check` writes nothing and fails naming each paragraph it would
  move, each unanchored one and each `Evidence:` line whose link does not
  resolve.

      mix gatehouse.openspec.evidence [--check]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Evidence

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [check: :boolean])
    root = Gatehouse.Config.root()
    check? = Keyword.get(opts, :check, false)

    if !check?, do: Enum.each(Evidence.write(root), &Mix.shell().info("rewrote #{&1}"))

    case Gatehouse.Gates.run_check(Evidence, root) do
      {:ok, _} -> :ok
      {:failed, text} when check? -> Mix.raise("openspec evidence:\n" <> text)
      {:failed, text} -> Mix.shell().info("openspec evidence: left in place\n" <> text)
    end
  end
end
