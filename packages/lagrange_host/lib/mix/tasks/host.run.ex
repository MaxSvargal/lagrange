defmodule Mix.Tasks.Host.Run do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Runs a host command a roles manifest declares"
  @moduledoc """
  Runs the script a registered roles manifest declares under `deploy: [commands: ...]` on the
  host as root, with `LAGRANGE_PRODUCT` set (`deployment/FR-275`). An undeclared name stops
  before any connection and lists the declared ones.

      mix host.run NAME [--host NAME] [--dry-run] [--json]

  `--dry-run` prints the command and runs nothing.
  """
  use Mix.Task

  alias LagrangeHost.Report

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, args, _} = OptionParser.parse(argv, strict: [host: :string] ++ Report.switches())
    root = File.cwd!()
    config = LagrangeHost.load(root)
    commands = LagrangeHost.Playbook.commands(config, root)
    name = List.first(args) || Mix.raise("host.run: name a command: #{declared(commands)}")
    task = "host.run #{name}"

    script =
      Map.get(commands, name) ||
        Mix.raise("host.run: no roles manifest declares #{name}; #{declared(commands)}")

    command = ["sudo", "-n", "env", "LAGRANGE_PRODUCT=#{config.release}", script]

    if opts[:dry_run] do
      Report.dry_run(
        task,
        target(config, root, opts[:host]),
        [
          LagrangeHost.Remote.ssh(target(config, root, opts[:host]), command)
        ],
        opts
      )
    else
      remote = Keyword.put(deps, :into, Report.stream(opts))

      case LagrangeHost.Remote.run(config, root, opts[:host], command, remote) do
        {:ok, 0} ->
          Report.finish(task, [Report.item("ok", name, Path.basename(script))], opts)

        {:ok, status} ->
          Report.finish(
            task,
            [
              Report.item(
                "fail",
                name,
                "#{Path.basename(script)} exited #{status}",
                "mix host.status"
              )
            ],
            opts
          )

        {:error, message} ->
          Mix.raise("host.run: #{message}")
      end
    end
  end

  defp declared(commands) when map_size(commands) == 0,
    do:
      "the registered roles manifests declare no command; regenerate the playbook with mix lagrange.host.playbook"

  defp declared(commands), do: "declared: " <> Enum.join(Enum.sort(Map.keys(commands)), ", ")

  defp target(config, root, host) do
    case LagrangeHost.Inventory.resolve(config, root, host) do
      {:ok, host} -> host.ssh
      {:error, message} -> Mix.raise("host.run: #{message}")
    end
  end
end
