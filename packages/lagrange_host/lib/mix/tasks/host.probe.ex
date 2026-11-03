defmodule Mix.Tasks.Host.Probe do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Starts a sandbox launch probe on the host and prints the launch state"
  @moduledoc """
  Starts the serving slot's probe unit, then prints `ok`, `never`, `stopped SHA UTC` or
  `unknown`, and fails when the probe did not pass. With `--capabilities` it instead
  prints each sandbox capability as the serving account sees it, with the hardening
  tier, and fails when a gating one is missing (`deployment/FR-219/S2`).

      mix host.probe [--host NAME] [--capabilities]
  """
  use Mix.Task

  alias LagrangeHost.Remote
  alias LagrangeHost.Report

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} =
      OptionParser.parse(argv, strict: [host: :string, json: :boolean, capabilities: :boolean])

    root = File.cwd!()
    config = LagrangeHost.load(root)
    remote = Keyword.put(deps, :into, Report.stream(opts))

    item =
      if opts[:capabilities],
        do: capabilities(config, root, opts[:host], remote),
        else: launch(config, root, opts[:host], remote)

    Report.finish("host.probe", [item], opts)
  end

  defp capabilities(config, root, host, remote) do
    command = LagrangeHost.host_command(config, :capabilities)

    case Remote.run(config, root, host, command, remote) do
      {:ok, 0} ->
        Report.item("ok", "capabilities", "every gating capability is available")

      {:ok, 1} ->
        Report.item(
          "fail",
          "capabilities",
          "a gating capability is missing; the rows above name it",
          "mix host.converge"
        )

      {:ok, status} ->
        Report.item(
          "fail",
          "capabilities",
          "probe-capabilities.sh exited #{status}",
          "mix host.status"
        )

      {:error, message} ->
        Mix.raise("host.probe: #{message}")
    end
  end

  defp launch(config, root, host, remote) do
    tool = "/usr/local/bin/#{config.release}-sandbox-launch"
    probed = Remote.run(config, root, host, ["sudo", tool, "probe"], remote)
    Remote.run(config, root, host, ["sudo", tool, "state"], remote)

    case probed do
      {:ok, 0} ->
        Report.item("ok", "sandbox-launch", "the serving release launches a sandbox")

      {:ok, _} ->
        Report.item(
          "fail",
          "sandbox-launch",
          "the serving release does not launch a sandbox",
          "mix host.logs --since '1h ago'"
        )

      {:error, message} ->
        Mix.raise("host.probe: #{message}")
    end
  end
end
