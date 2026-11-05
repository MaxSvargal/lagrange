defmodule Mix.Tasks.Gatehouse.Openspec.AshSync do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Regenerates each capability's contract.md from the Ash DSL"
  @moduledoc """
  Renders the Ash domains of the project's own apps into each capability's
  `contract.md` (`verification/FR-074`, `verification/FR-1069`); see
  `Gatehouse.OpenSpec.AshSync`. `--check` writes nothing and fails on a
  stale file, or on an undescribed-action count over the `ash_sync:
  [ceiling:]` file.

      mix gatehouse.openspec.ash_sync [--check] [--capability NAME]
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [check: :boolean, capability: :string])
    check? = Keyword.get(opts, :check, false)

    Gatehouse.Config.root()
    |> Gatehouse.OpenSpec.AshSync.run(Gatehouse.OpenSpec.AshSync.project_domains(),
      check: check?,
      capability: opts[:capability]
    )
    |> Gatehouse.OpenSpec.AshSync.report(check?)
  end
end
