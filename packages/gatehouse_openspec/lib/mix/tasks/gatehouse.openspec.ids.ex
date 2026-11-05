defmodule Mix.Tasks.Gatehouse.Openspec.Ids do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Fails when a requirement id is claimed twice"
  @moduledoc """
  Fails when a requirement id is claimed by two in-flight changes, ADDED
  under an id a spec holds, modified under a spec that does not hold it, or
  held twice by the specs.

      mix gatehouse.openspec.ids
      mix gatehouse.openspec.ids --list   # every collision, with its claimants
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{Ids, Tree}

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [list: :boolean])

    collisions = Ids.collisions(Tree.load(Gatehouse.Config.root()))

    if opts[:list], do: Enum.each(collisions, &Mix.shell().info("  " <> Ids.describe(&1)))

    case collisions do
      [] ->
        Mix.shell().info("id collisions: 0")

      found ->
        Gatehouse.Friction.record(Gatehouse.Config.root(), "ids", Enum.map(found, &friction/1))

        Mix.raise(
          "id collisions: #{length(found)}\n" <>
            Enum.map_join(found, "\n", &("  " <> Ids.describe(&1)))
        )
    end
  end

  # One friction row per kind of collision (`verification/FR-1106`).
  defp friction({_id, kind, _claimants}) do
    fix =
      case kind do
        :two_changes -> "renumber one claim with `mix gatehouse.openspec.id_next CAPABILITY`"
        :also_in_spec -> "renumber it with `mix gatehouse.openspec.id_next`, or MODIFY the spec's"
        :misfiled -> "move the delta under the spec that holds the id"
        _duplicate -> "give each requirement heading its own id"
      end

    {"Gatehouse.OpenSpec.Ids.collisions:#{kind}", fix}
  end
end
