defmodule Mix.Tasks.Host.Gateway do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Runs `mix host.run gateway`"
  @moduledoc """
  The name `mix host.run gateway` keeps (`deployment/FR-275`): the switch `lagrange_hosting`
  declares (`deployment/FR-233/S1`).

      mix host.gateway [--host NAME] [--dry-run] [--json]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    Mix.Task.reenable("host.run")
    Mix.Tasks.Host.Run.run(["gateway" | argv], deps)
  end
end
