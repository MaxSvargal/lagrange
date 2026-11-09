defmodule Mix.Tasks.Host.Graders do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Runs the production-host graders on the host"
  @moduledoc """
  Pushes this checkout to the host and runs the product's `ops/host/graders.sh` there, or
  Lagrange's when the product ships none (`deployment/FR-267`), which runs the
  `production-host` graders as the build account. The arguments go to `graders.sh`.

      mix host.graders [--host NAME] [--json] [CHANGE_ID | --file CONTRACT [--only TAG | --root]]

  `--json` prints the result as one `{status, item, detail, next}` object, and the
  graders' output on stderr.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, rest, _} =
      OptionParser.parse(argv,
        strict: [host: :string, file: :keep, only: :string, root: :boolean, json: :boolean]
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

    {script, env} = LagrangeHost.workstation_script(config, root, "graders.sh")
    runner = Keyword.get(deps, :runner, &System.cmd/3)

    item =
      case runner.(script, args,
             into: LagrangeHost.Report.stream(opts),
             stderr_to_stdout: true,
             cd: root,
             env: env
           ) do
        {_, 0} ->
          LagrangeHost.Report.item("ok", "graders", "every grader passed")

        {_, status} ->
          LagrangeHost.Report.item(
            "fail",
            "graders",
            "graders.sh exited #{status}",
            "mix host.status"
          )
      end

    LagrangeHost.Report.finish("host.graders", [item], opts)
  end
end
