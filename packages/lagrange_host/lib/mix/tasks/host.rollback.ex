defmodule Mix.Tasks.Host.Rollback do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Switches the host back to its previous release"
  @moduledoc """
  Runs the product's `ops/host/deploy.sh --rollback` on the host: under the deploy lock,
  `release.sh rollback` as the cutover account, recorded in `deploys.log`. It refuses
  when no previous release is kept. Ends with `host.status`.

      mix host.rollback [--host NAME]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [host: :string])
    root = File.cwd!()
    config = LagrangeHost.load(root)

    rollback = ["sudo", "-n", "/opt/axonn/build/ops/host/deploy.sh", "--rollback"]
    status = ["sudo", "/usr/local/bin/axonn-status"]

    with {:ok, 0} <- LagrangeHost.Remote.run(config, root, opts[:host], rollback),
         {:ok, 0} <- LagrangeHost.Remote.run(config, root, opts[:host], status) do
      :ok
    else
      {:ok, status} -> Mix.raise("host.rollback: the host command exited #{status}")
      {:error, message} -> Mix.raise("host.rollback: #{message}")
    end
  end
end
