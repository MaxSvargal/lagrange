defmodule Mix.Tasks.Gatehouse.Openspec.AshSync do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Regenerates each capability's contract.md from the Ash DSL"
  @moduledoc """
  Renders the Ash domains of the project's own apps into each capability's
  `contract.md` (`verification/FR-074`, `verification/FR-1069`); see
  `Gatehouse.OpenSpec.AshSync`. `--check` writes nothing and fails on a
  stale file, on a region edited by hand (`verification/FR-1222`), or on an
  undescribed-action count over the `ash_sync:
  [ceiling:]` file; on a checkout that is not the base it regenerates the
  sections first (`gates/FR-2000`).

      mix gatehouse.openspec.ash_sync [--check] [--capability NAME]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.AshSync

  @requirements ["app.config"]

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [check: :boolean, capability: :string])
    check? = Keyword.get(opts, :check, false)
    root = Gatehouse.Config.root()
    domains = AshSync.project_domains()

    if check? and Gatehouse.Base.skip(root, Gatehouse.Base.ref(root)) == nil,
      do: AshSync.run(root, domains, capability: opts[:capability])

    root
    |> AshSync.run(domains, check: check?, capability: opts[:capability])
    |> AshSync.report(check?)
  end
end
