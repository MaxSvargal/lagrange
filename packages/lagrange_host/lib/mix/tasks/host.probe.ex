defmodule Mix.Tasks.Host.Probe do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Starts a sandbox launch probe on the host and prints the launch state"
  @moduledoc """
  Starts the serving slot's probe unit, then prints `ok`, `never`, `stopped SHA UTC` or
  `unknown`, and fails when the probe did not pass.

      mix host.probe [--host NAME]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [host: :string])
    root = File.cwd!()
    config = LagrangeHost.load(root)
    tool = "/usr/local/bin/axonn-sandbox-launch"

    probed = LagrangeHost.Remote.run(config, root, opts[:host], ["sudo", tool, "probe"])
    LagrangeHost.Remote.run(config, root, opts[:host], ["sudo", tool, "state"])

    case probed do
      {:ok, 0} -> :ok
      {:ok, _} -> Mix.raise("host.probe: the serving release does not launch a sandbox")
      {:error, message} -> Mix.raise("host.probe: #{message}")
    end
  end
end
