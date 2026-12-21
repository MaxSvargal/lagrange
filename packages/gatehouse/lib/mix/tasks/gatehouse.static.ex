defmodule Mix.Tasks.Gatehouse.Static do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs the static steps a landing runs on its merged tree"
  @moduledoc """
  Runs `Gatehouse.StaticCheck` on the project (`gates/FR-1992`): names every
  tracked `.ex` and `.exs` file that does not parse, then runs the gate's
  `compile`, `format` and `credo` steps, and `migrations` when the gate
  enables it. Exits 1 on any red.

      mix gatehouse.static
  """
  use Mix.Task

  alias Gatehouse.{StaticCheck, StepRun}

  @impl Mix.Task
  def run(_argv) do
    root = Gatehouse.Config.root()

    case StaticCheck.unparsed(root) do
      [] ->
        Mix.shell().info("parse: every tracked .ex and .exs file parses")

      found ->
        Mix.shell().error("parse: red\n" <> StaticCheck.format(found))
        exit({:shutdown, 1})
    end

    names = root |> StepRun.names() |> StaticCheck.steps()

    Mix.Task.run("gatehouse.step", [Enum.join(names, ",")])
  end
end
