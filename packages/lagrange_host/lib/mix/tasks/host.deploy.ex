defmodule Mix.Tasks.Host.Deploy do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Deploys HEAD to the platform host and reads its status"
  @moduledoc """
  Sends this checkout's commit to the host and runs the product's `ops/host/deploy.sh`
  there, keeps the full output in `~/.local/state/axonn/deploys/`, then runs `host.status`.

      mix host.deploy [--host NAME] [--no-start]

  The host half holds the deploy lock, so a second deploy is refused while one runs.
  The new slot's setup runs the product's boot checks first (`platform/FR-073`), so a
  failing check stops the deploy before the switch and its lines print here.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [host: :string, no_start: :boolean])
    root = File.cwd!()
    config = LagrangeHost.load(root)

    host =
      case LagrangeHost.Inventory.resolve(config, root, opts[:host]) do
        {:ok, host} -> host
        {:error, message} -> Mix.raise("host.deploy: #{message}")
      end

    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root)
    log = LagrangeHost.Deploy.log_path(String.trim(sha))
    args = ["--push", host.ssh] ++ if(opts[:no_start], do: ["--no-start"], else: [])
    Mix.shell().info("host.deploy: output kept in #{log}")

    deploy =
      LagrangeHost.Deploy.tee(Path.join(root, "ops/host/deploy.sh"), args, log, cd: root)

    status = status(config, root, opts[:host])

    cond do
      deploy != 0 -> Mix.raise("host.deploy: deploy.sh exited #{deploy}; output in #{log}")
      status != 0 -> Mix.raise("host.deploy: deployed, but an item needs attention")
      true -> :ok
    end
  end

  defp status(config, root, name) do
    case LagrangeHost.Remote.run(config, root, name, LagrangeHost.host_command(config, :status)) do
      {:ok, status} -> status
      {:error, message} -> Mix.raise("host.deploy: #{message}")
    end
  end
end
