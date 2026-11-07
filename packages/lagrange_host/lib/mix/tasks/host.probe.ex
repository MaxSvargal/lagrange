defmodule Mix.Tasks.Host.Probe do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Starts a sandbox launch probe on the host and prints the launch state"
  @moduledoc """
  Starts the serving slot's probe unit, then prints `ok`, `never`, `stopped SHA UTC` or
  `unknown`, and fails when the probe did not pass. It then reports the sandbox gateway's
  unit state from `lagrange-status`, naming the reader when the host lacks it
  (`deployment/FR-219`), and the descriptor headroom of each active unit an extension names,
  failing when one holds 80% of its soft limit or more (`deployment/FR-213`).

  With `--loop [--account NAME]` it instead reads, as each loop account over SSH, what a loop
  run would miss (`deployment/FR-251`): the pinned tools, `inotifywait` and the inotify
  floor, `bwrap`, the loop database, each mirror and clone, the rootless Docker engine with
  `buildx`, `socat`, the `phx_new` archive, a test server named by the host, and the agent CLI.
  It prints one row per account and item and fails when one row fails.

  With `--capabilities` it instead prints each sandbox capability as the serving account
  sees it, with the hardening tier, and fails when a gating one is missing
  (`deployment/FR-233/S2`).

      mix host.probe [--host NAME] [--capabilities]
      mix host.probe --loop [--host NAME] [--account NAME] [--json]
  """
  use Mix.Task

  alias LagrangeHost.Remote
  alias LagrangeHost.Report

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} =
      OptionParser.parse(argv,
        strict: [
          host: :string,
          json: :boolean,
          capabilities: :boolean,
          loop: :boolean,
          account: :string
        ]
      )

    root = File.cwd!()
    config = LagrangeHost.load(root)
    remote = &Remote.read(config, root, opts[:host], &1, Keyword.put(deps, :into, &2))
    streamed = Report.stream(opts)

    items =
      cond do
        opts[:loop] -> LagrangeHost.LoopProbe.items(config, root, opts, deps)
        opts[:capabilities] -> [capabilities(config, &remote.(&1, streamed))]
        true -> launch(config, remote, streamed)
      end

    Report.finish("host.probe", items, opts)
  end

  defp capabilities(config, remote) do
    case remote.(LagrangeHost.host_command(config, :capabilities)) do
      {:ok, _, 0} ->
        Report.item("ok", "capabilities", "every gating capability is available")

      {:ok, _, 1} ->
        Report.item(
          "fail",
          "capabilities",
          "a gating capability is missing; the rows above name it",
          "mix host.converge"
        )

      {:ok, _, status} ->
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

  defp launch(config, remote, streamed) do
    tool = "/usr/local/bin/#{config.release}-sandbox-launch"
    probed = remote.(["sudo", tool, "probe"], streamed)
    remote.(["sudo", tool, "state"], streamed)

    item =
      case probed do
        {:ok, _, 0} ->
          Report.item("ok", "sandbox-launch", "the serving release launches a sandbox")

        {:ok, _, _} ->
          Report.item(
            "fail",
            "sandbox-launch",
            "the serving release does not launch a sandbox",
            "mix host.logs --since '1h ago'"
          )

        {:error, message} ->
          Mix.raise("host.probe: #{message}")
      end

    gateway = remote.(LagrangeHost.host_command(config, :status) ++ ["gateway"], "")
    counted = remote.(["sudo", "/usr/local/bin/#{config.release}-descriptors"], "")
    [item | gateway(gateway, config)] ++ descriptors(counted, config)
  end

  defp gateway({:ok, output, status}, config) do
    gateway = Enum.filter(Report.parse(output, config.release), &(&1.item == "gateway"))

    if gateway == [] and status != 0 and Report.reader_missing?(output, config.status),
      do: [Report.reader_missing(config.status)],
      else: gateway
  end

  defp gateway({:error, message}, _config), do: Mix.raise("host.probe: #{message}")

  defp descriptors({:ok, output, status}, config) do
    case Report.parse(output, config.release) do
      [] when status != 0 ->
        [
          Report.item(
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
