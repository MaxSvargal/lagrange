defmodule Mix.Tasks.Host.Status do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Reads the host's health in one call"
  @moduledoc """
  Prints the platform host's release, failed units, backup signals, drift summary and
  volumes, one `ok|warn|fail ITEM DETAIL` line each, and fails when any item does.

      mix host.status [--host NAME]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [host: :string])
    root = File.cwd!()
    config = LagrangeHost.load(root)

    case LagrangeHost.Remote.run(
           config,
           root,
           opts[:host],
           LagrangeHost.host_command(config, :status)
         ) do
      {:ok, 0} -> :ok
      {:ok, _} -> Mix.raise("host.status: an item needs attention")
      {:error, message} -> Mix.raise("host.status: #{message}")
    end
  end
end
