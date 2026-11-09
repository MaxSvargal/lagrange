defmodule Mix.Tasks.Gatehouse.Openspec.ScenarioSkeleton do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints a keyed test for a scenario that fails until its body is written"
  @moduledoc """
  Prints `Gatehouse.OpenSpec.ScenarioSkeleton` for a scenario of a living
  spec or an active change (`testing/FR-018`); writes no file. An unknown
  id fails naming it.

      mix gatehouse.openspec.scenario_skeleton <id> [--action Mod.action]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{ScenarioSkeleton, Show}

  @impl Mix.Task
  def run(argv) do
    case OptionParser.parse(argv, strict: [action: :string]) do
      {opts, [id], []} ->
        scenario =
          Show.scenario(Gatehouse.Config.root(), id) ||
            Mix.raise("scenario skeleton: no scenario #{id} in a living spec or an active change")

        case ScenarioSkeleton.render(scenario, opts[:action]) do
          {:ok, source} -> Mix.shell().info(source)
          {:error, message} -> Mix.raise("scenario skeleton: " <> message)
        end

      _ ->
        Mix.raise("usage: mix gatehouse.openspec.scenario_skeleton <id> [--action Mod.action]")
    end
  end
end
