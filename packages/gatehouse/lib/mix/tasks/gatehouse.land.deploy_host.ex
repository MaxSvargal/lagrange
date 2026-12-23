defmodule Mix.Tasks.Gatehouse.Land.DeployHost do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints the host alias a green landing of main deploys to"
  @moduledoc """
  Prints `deploy-host: HOST` for `land: [deploy: [host: HOST]]` in `.gatehouse.exs`, the
  host alias the CI host's deploy after a green landing of `main` passes to
  `mix host.deploy --host` (`deployment/FR-1496`). Prints nothing when the
  key is unset or names a staging script (`deploy: [staging: "SCRIPT"]`, which the
  CI host runs itself), and fails naming the key when its value is neither.

      mix gatehouse.land.deploy_host
  """
  use Mix.Task

  @impl Mix.Task
  def run([]) do
    case Keyword.fetch(Gatehouse.Config.section(:land), :deploy) do
      :error ->
        :ok

      {:ok, [host: host]} when is_binary(host) and host != "" ->
        Mix.shell().info("deploy-host: #{host}")

      {:ok, [staging: script]} when is_binary(script) and script != "" ->
        :ok

      {:ok, other} ->
        Mix.raise(
          "land: [deploy: #{inspect(other)}] in .gatehouse.exs is not [host: ALIAS], " <>
            "ALIAS a host of the product's inventory"
        )
    end
  end

  def run(_argv), do: Mix.raise("Usage: mix gatehouse.land.deploy_host")
end
