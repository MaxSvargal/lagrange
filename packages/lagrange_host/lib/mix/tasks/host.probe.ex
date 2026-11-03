defmodule Mix.Tasks.Host.Probe do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Starts a sandbox launch probe on the host and prints the launch state"
  @moduledoc """
  Starts the serving slot's probe unit, then prints `ok`, `never`, `stopped SHA UTC` or
  `unknown`, and fails when the probe did not pass. It then reports the descriptor headroom
  of each active unit an extension names, and fails when one holds 80% of its soft limit or
  more (`deployment/FR-213`).

      mix host.probe [--host NAME]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} = OptionParser.parse(argv, strict: [host: :string, json: :boolean])
    root = File.cwd!()
    config = LagrangeHost.load(root)
    tool = "/usr/local/bin/#{config.release}-sandbox-launch"
    remote = &LagrangeHost.Remote.read(config, root, opts[:host], &1, Keyword.merge(deps, &2))

    into = [into: LagrangeHost.Report.stream(opts)]
    probed = remote.(["sudo", tool, "probe"], into)
    remote.(["sudo", tool, "state"], into)

    item =
      case probed do
        {:ok, _, 0} ->
          LagrangeHost.Report.item(
            "ok",
            "sandbox-launch",
            "the serving release launches a sandbox"
          )

        {:ok, _, _} ->
          LagrangeHost.Report.item(
            "fail",
            "sandbox-launch",
            "the serving release does not launch a sandbox",
            "mix host.logs --since '1h ago'"
          )

        {:error, message} ->
          Mix.raise("host.probe: #{message}")
      end

    counted = remote.(["sudo", "/usr/local/bin/#{config.release}-descriptors"], into: "")
    LagrangeHost.Report.finish("host.probe", [item | descriptors(counted, config)], opts)
  end

  defp descriptors({:ok, output, status}, config) do
    case LagrangeHost.Report.parse(output, config.release) do
      [] when status != 0 ->
        [
          LagrangeHost.Report.item(
            "warn",
            "descriptors",
            "the descriptor reader exited #{status}; mix host.converge installs it"
          )
        ]

      items ->
        items
    end
  end

  defp descriptors({:error, message}, _config), do: Mix.raise("host.probe: #{message}")
end
