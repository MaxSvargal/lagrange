defmodule Mix.Tasks.Lagrange.Services.Up do
  use Boundary, classify_to: Lagrange.Platform.Application
  @shortdoc "Starts the product's development PostgreSQL and object store"

  @moduledoc """
  Starts PostgreSQL on `127.0.0.1:${LAGRANGE_DB_PORT:-5434}` and Garage on 9002 and 9003 from
  the kernel's `priv/services/compose.yml`, on the images the framework's `services.env` pins
  with the product's merged over it. Data stays in named volumes across restarts
  (`deployment/FR-282`). A product keeps no compose file of its own.

      mix lagrange.services.up
  """
  @moduledoc tier: :public
  use Mix.Task

  @impl Mix.Task
  def run(_argv), do: compose(File.cwd!(), ["up", "-d", "--wait"])

  @doc false
  @spec compose(Path.t(), [String.t()]) :: :ok
  def compose(root, action) do
    {cmd, args} = command(root, action)

    case System.cmd(cmd, args, into: IO.stream(), stderr_to_stdout: true) do
      {_out, 0} -> :ok
      {_out, status} -> Mix.raise("docker compose #{Enum.join(action, " ")} exited #{status}")
    end
  end

  @doc """
  The `docker compose` command for `action`, with the merged pins written to
  `services.env` under the build path as its `--env-file`.
  """
  @spec command(Path.t(), [String.t()]) :: {String.t(), [String.t()]}
  def command(root, action) do
    env_file = Path.join(Mix.Project.build_path(), "services.env")
    File.mkdir_p!(Path.dirname(env_file))

    File.write!(
      env_file,
      root
      |> LagrangeHost.ServicesOutdated.read()
      |> Enum.sort()
      |> Enum.map_join(fn {k, v} -> "#{k}=#{v}\n" end)
    )

    {"docker",
     [
       "compose",
       "-p",
       project(root),
       "-f",
       Application.app_dir(:lagrange_kernel, "priv/services/compose.yml")
     ] ++
       ["--env-file", env_file | action]}
  end

  defp project(root) do
    name = Mix.Project.config()[:app] || System.get_env("LAGRANGE_PRODUCT") || Path.basename(root)
    "#{name}-dev" |> String.downcase() |> String.replace(~r/[^a-z0-9_-]/, "-")
  end
end
