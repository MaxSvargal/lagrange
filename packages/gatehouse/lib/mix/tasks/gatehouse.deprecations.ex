defmodule Mix.Tasks.Gatehouse.Deprecations do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Reports each deprecation past its removal date"
  @moduledoc """
  Reports each `@deprecated`, `@doc deprecated:` and `@moduledoc deprecated:`
  past its `Removed after YYYY-MM-DD.` date, and each with no date
  (`testing/FR-300`). With `--fail-after DAYS` it fails on one more than that
  many days past.

      mix gatehouse.deprecations
      mix gatehouse.deprecations --fail-after 30
  """
  use Mix.Task

  alias Gatehouse.Deprecations

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} = OptionParser.parse!(argv, strict: [fail_after: :integer])
    findings = Deprecations.findings(Gatehouse.Config.root(), Date.utc_today(), opts[:fail_after])
    text = Enum.map_join(findings, "\n", &Gatehouse.Finding.describe/1)

    cond do
      findings == [] ->
        Mix.shell().info("deprecations: none past its removal date")

      Enum.any?(findings, & &1.blocking) ->
        Mix.raise("deprecations:\n" <> text)

      true ->
        Mix.shell().info([:yellow, "deprecations: reported\n", text])
        {:warned, text}
    end
  end
end
