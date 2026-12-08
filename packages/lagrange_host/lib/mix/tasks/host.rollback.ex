defmodule Mix.Tasks.Host.Rollback do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Switches the host back to its previous release"
  @moduledoc """
  Runs the product's `ops/host/deploy.sh --rollback` on the host, or as the cutover account
  Lagrange's installed `/usr/local/lib/lagrange/<release>/bin/deploy.sh --rollback`, with no root
  (`deployment/FR-1499/S2`): under the deploy lock, `release.sh rollback` as the cutover account,
  recorded in `deploys.log`. It refuses
  when no previous release is kept. Ends with `host.status`.

      mix host.rollback [--host NAME] [--dry-run] [--json]

  `--dry-run` prints the rollback and status commands and runs neither.
  """
  use Mix.Task

  alias LagrangeHost.Report

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} =
      OptionParser.parse(argv, strict: [host: :string, instance: :string] ++ Report.switches())

    root = File.cwd!()
    config = LagrangeHost.instance!(LagrangeHost.load(root), root, opts[:instance])
    host = opts[:host]

    if opts[:dry_run] do
      target = target(config, root, host)

      Report.dry_run(
        "host.rollback",
        target,
        [
          LagrangeHost.Remote.ssh(target, LagrangeHost.host_command(config, :rollback, root)),
          LagrangeHost.Remote.ssh(target, LagrangeHost.host_command(config, :status))
        ],
        opts
      )
    else
      remote = Keyword.put(deps, :into, Report.stream(opts))

      case LagrangeHost.Remote.run(
             config,
             root,
             host,
             LagrangeHost.host_command(config, :rollback, root),
             remote
           ) do
        {:ok, 0} ->
          Report.finish("host.rollback", Report.status(config, root, host, deps), opts)

        {:ok, status} ->
          Report.finish(
            "host.rollback",
            [
              Report.item(
                "fail",
                "rollback",
                "deploy.sh --rollback exited #{status}",
                "mix host.status"
              )
            ],
            opts
          )

        {:error, message} ->
          Mix.raise("host.rollback: #{message}")
      end
    end
  end

  defp target(config, root, host) do
    case LagrangeHost.Inventory.resolve(config, root, host) do
      {:ok, host} -> host.ssh
      {:error, message} -> Mix.raise("host.rollback: #{message}")
    end
  end
end
