defmodule Mix.Tasks.Host.Status do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Reads the host's health in one call"
  @moduledoc """
  Prints the platform host's release, failed units, readiness, backup signals, drift summary,
  volumes, sandbox gateway and sandbox capacity (`deployment/FR-429`), one
  `ok|warn|fail ITEM DETAIL` line each, then the next command of each failing item, and fails
  when any item does. A host without `lagrange-status` gets one failing `lagrange-status`
  item that names it (`deployment/FR-219`).

      mix host.status [--host NAME] [--json]

  `--json` prints one `{status, item, detail, next}` object per line instead.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} =
      OptionParser.parse(argv,
        strict: [host: :string, instance: :string] ++ LagrangeHost.Report.switches()
      )

    root = File.cwd!()
    config = LagrangeHost.instance!(LagrangeHost.load(root), root, opts[:instance])
    items = LagrangeHost.Report.status(config, root, opts[:host], deps)
    LagrangeHost.Report.finish("host.status", items, opts)
  end
end
