defmodule Mix.Tasks.Host.Gateway do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Switches the host's sandbox gateway to the release the last deploy locked"
  @moduledoc """
  Runs the platform's `gateway-switch.sh` on the host (`deployment/FR-233/S1`): under
  the deploy lock it points the gateway at the locked release, restarts it, probes a
  sandbox launch through it and reports how many running sandboxes came back. A failed
  probe disables the gateway and the deploy line records `degraded`.

      mix host.gateway [--host NAME] [--dry-run] [--json]

  `--dry-run` prints the command and runs nothing.
  """
  use Mix.Task

  alias LagrangeHost.Report

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} = OptionParser.parse(argv, strict: [host: :string] ++ Report.switches())
    root = File.cwd!()
    config = LagrangeHost.load(root)
    host = opts[:host]
    command = LagrangeHost.host_command(config, :gateway)

    if opts[:dry_run] do
      target = target(config, root, host)
      Report.dry_run("host.gateway", target, [LagrangeHost.Remote.ssh(target, command)], opts)
    else
      remote = Keyword.put(deps, :into, Report.stream(opts))

      case LagrangeHost.Remote.run(config, root, host, command, remote) do
        {:ok, 0} ->
          Report.finish(
            "host.gateway",
            [
              Report.item(
                "ok",
                "gateway",
                "the deploy line above says whether it adopted the sandboxes"
              )
            ],
            opts
          )

        {:ok, status} ->
          Report.finish(
            "host.gateway",
            [
              Report.item(
                "fail",
                "gateway",
                "gateway-switch.sh exited #{status}",
                "mix host.status"
              )
            ],
            opts
          )

        {:error, message} ->
          Mix.raise("host.gateway: #{message}")
      end
    end
  end

  defp target(config, root, host) do
    case LagrangeHost.Inventory.resolve(config, root, host) do
      {:ok, host} -> host.ssh
      {:error, message} -> Mix.raise("host.gateway: #{message}")
    end
  end
end
