defmodule Mix.Tasks.Host.Graders do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Runs the production-host graders on the host"
  @moduledoc """
  Pushes this checkout to the host and runs the product's `ops/host/graders.sh` there, which
  runs the `production-host` graders as the build account. The arguments go to `graders.sh`.

      mix host.graders [--host NAME] [CHANGE_ID | --file CONTRACT [--only TAG | --root]]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, rest, _} =
      OptionParser.parse(argv,
        strict: [host: :string, file: :keep, only: :string, root: :boolean]
      )

    root = File.cwd!()
    config = LagrangeHost.load(root)

    host =
      case LagrangeHost.Inventory.resolve(config, root, opts[:host]) do
        {:ok, host} -> host
        {:error, message} -> Mix.raise("host.graders: #{message}")
      end

    files = for {:file, file} <- opts, do: ["--file", file]
    only = if opts[:only], do: ["--only", opts[:only]], else: []
    flags = if opts[:root], do: ["--root"], else: []
    args = ["--push", host.ssh] ++ List.flatten(files) ++ only ++ flags ++ rest

    case System.cmd(Path.join(root, "ops/host/graders.sh"), args,
           into: IO.stream(),
           stderr_to_stdout: true,
           cd: root
         ) do
      {_, 0} -> :ok
      {_, status} -> Mix.raise("host.graders: graders.sh exited #{status}")
    end
  end
end
