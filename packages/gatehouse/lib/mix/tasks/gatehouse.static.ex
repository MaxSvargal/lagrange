defmodule Mix.Tasks.Gatehouse.Static do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs the static steps a landing runs on its merged tree"
  @moduledoc """
  Runs `Gatehouse.StaticCheck` on the project (`gates/FR-1992`): names every
  tracked `.ex` and `.exs` file that does not parse, then runs the gate's
  `compile`, `format` and `credo` steps, and `migrations` when the gate
  enables it, and the steps of `handback: [cheap: [STEP]]`. Exits 1 on any red.

      mix gatehouse.static
      mix gatehouse.static --format json   # one JSON object per step
      mix gatehouse.static --changed       # `Gatehouse.Handback.Quick.static/1`: a row per step
  """
  use Mix.Task

  alias Gatehouse.{StaticCheck, StepRun}

  @impl Mix.Task
  def run(argv) do
    {opts, _args} = OptionParser.parse!(argv, strict: [format: :string, changed: :boolean])
    root = Gatehouse.Config.root()
    if opts[:changed], do: Gatehouse.Handback.Quick.static(root), else: whole(root, argv, opts)
  end

  defp whole(root, argv, opts) do
    case StaticCheck.unparsed(root) do
      [] ->
        if opts[:format] != "json",
          do: Mix.shell().info("parse: every tracked .ex and .exs file parses")

      found ->
        Mix.shell().error("parse: red\n" <> StaticCheck.format(found))
        if opts[:format] == "json", do: Mix.shell().info(JSON.encode!(parse_row(found)))
        exit({:shutdown, 1})
    end

    cheap = Gatehouse.Config.section(:handback, root)[:cheap] || []
    names = root |> StepRun.names() |> StaticCheck.steps(cheap)

    Mix.Task.run("gatehouse.step", [Enum.join(names, ",") | argv])
  end

  defp parse_row(found) do
    findings =
      for {path, why} <- found, do: %{file: path, message: why, fix: "make the file parse"}

    %{step: "parse", status: "blocked", findings: findings}
  end
end
