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
    {opts, _, _} = OptionParser.parse(argv, strict: [host: :string, json: :boolean])
    root = File.cwd!()
    config = LagrangeHost.load(root)
    tool = "/usr/local/bin/#{config.release}-sandbox-launch"

    into = [into: LagrangeHost.Report.stream(opts)]
    probed = LagrangeHost.Remote.run(config, root, opts[:host], ["sudo", tool, "probe"], into)
    LagrangeHost.Remote.run(config, root, opts[:host], ["sudo", tool, "state"], into)

    item =
      case probed do
        {:ok, 0} ->
          LagrangeHost.Report.item(
            "ok",
            "sandbox-launch",
            "the serving release launches a sandbox"
          )

        {:ok, _} ->
          LagrangeHost.Report.item(
            "fail",
            "sandbox-launch",
            "the serving release does not launch a sandbox",
            "mix host.logs --since '1h ago'"
          )

        {:error, message} ->
          Mix.raise("host.probe: #{message}")
      end

    LagrangeHost.Report.finish("host.probe", [item], opts)
  end
end
