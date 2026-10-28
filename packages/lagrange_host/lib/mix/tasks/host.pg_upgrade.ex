defmodule Mix.Tasks.Host.PgUpgrade do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Upgrades the host's PostgreSQL clusters to a new major"
  @moduledoc """
  Pushes the package's `pg-upgrade.sh` to the host and runs it there with the product's
  playbook, `playbook` of `ops/host.exs` under the deployed release. Without `--apply` it
  only checks that the upgrade can go ahead.

      mix host.pg_upgrade [--host NAME] [--to 18] [--apply]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} =
      OptionParser.parse(argv, strict: [host: :string, to: :integer, apply: :boolean])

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
    args = ["--push", host.ssh, "--playbook", playbook] ++ to ++ apply

    case System.cmd(script, args, into: IO.stream(), stderr_to_stdout: true) do
      {_, 0} -> :ok
      {_, status} -> Mix.raise("host.pg_upgrade: pg-upgrade.sh exited #{status}")
    end
  end
end
