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
        fixes = Enum.map(found, &fix_key/1)

        Gatehouse.Friction.record(
          Gatehouse.Config.root(),
          "ids",
          Enum.map(fixes, &Gatehouse.Refusal.friction/1)
        )

        Mix.raise(
          "id collisions: #{length(found)}\n" <>
            Enum.map_join(found, "\n", &("  " <> Ids.describe(&1))) <>
            "\n" <> Gatehouse.Refusal.lines(fixes)
        )
    end
  end

  # verification/FR-1102: the `Gatehouse.Refusal` key of each collision kind.
  defp fix_key({_id, kind, _where}) when kind in [:two_changes, :also_in_spec],
    do: "ids.claimed_twice"

  defp fix_key({_id, :misfiled, _where}), do: "ids.misfiled"

  defp fix_key({_id, kind, _where}) when kind in [:duplicate_heading, :duplicate_across],
    do: "ids.duplicate_heading"
end
