defmodule Mix.Tasks.Host.PgUpgrade do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Upgrades the host's PostgreSQL clusters to a new major"
  @moduledoc """
  Pushes the package's `pg-upgrade.sh` to the host and runs it there with the product's
  playbook, `playbook` of `ops/host.exs` under the deployed release. Without `--apply` it
  only checks that the upgrade can go ahead.

      mix host.pg_upgrade [--host NAME] [--to 18] [--apply] [--dry-run] [--json]

  `--dry-run` prints the command and the host and runs nothing.
  """
  use Mix.Task

  alias LagrangeHost.Report

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} =
      OptionParser.parse(argv,
        strict: [host: :string, to: :integer, apply: :boolean] ++ Report.switches()
      )

    root = File.cwd!()
    config = LagrangeHost.load(root)

    host =
      case LagrangeHost.Inventory.resolve(config, root, opts[:host]) do
        {:ok, host} -> host
        {:error, message} -> Mix.raise("host.pg_upgrade: #{message}")
      end

    playbook = Path.join("/opt/#{config.release}/deployed/current", config.playbook)
    to = if opts[:to], do: ["--to", Integer.to_string(opts[:to])], else: []
    apply = if opts[:apply], do: ["--apply"], else: []
    script = Path.join(LagrangeHost.priv(), "bin/pg-upgrade.sh")
    args = ["--push", host.ssh, "--playbook", playbook, "--limit", host.name] ++ to ++ apply

    if opts[:dry_run] do
      Report.dry_run("host.pg_upgrade", host.ssh, [{script, args}], opts)
    else
      runner = Keyword.get(deps, :runner, &System.cmd/3)

      item =
        case runner.(script, args, into: Report.stream(opts), stderr_to_stdout: true) do
          {_, 0} ->
            Report.item(
              "ok",
              "pg_upgrade",
              if(opts[:apply], do: "upgraded", else: "can go ahead")
            )

          {_, status} ->
            Report.item(
              "fail",
              "pg_upgrade",
              "pg-upgrade.sh exited #{status}",
              "mix host.pg_upgrade" <> Enum.map_join(to, &(" " <> &1))
            )
        end

      Report.finish("host.pg_upgrade", [item], opts)
    end
  end
end
