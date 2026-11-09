defmodule LagrangeHost.LegacyNamesTest do
  @moduledoc "`deployment/FR-093/S3`: a task that moves an old `axonn-` name aside skips a host whose product owns that name."
  use ExUnit.Case, async: true

  @roles Path.join(LagrangeHost.priv(), "ansible/roles")
  @guard "'axonn' not in"

  defp guarded?(task),
    do: task |> Map.get("when", []) |> List.wrap() |> Enum.any?(&String.contains?(&1, @guard))

  defp unguarded(tasks, file, inherited) when is_list(tasks) do
    Enum.flat_map(tasks, fn task ->
      guard = inherited or guarded?(task)

      case task do
        %{"block" => block} ->
          unguarded(block, file, guard)

        _ ->
          body = task |> Map.drop(["name", "when"]) |> inspect()

          if String.contains?(body, "axonn-") and not guard,
            do: ["#{file}: #{task["name"]}"],
            else: []
      end
    end)
  end

  defp unguarded(_, _, _), do: []

  @tag scenario: "deployment/FR-093/S3"
  test "each old-name task skips a host whose product is named axonn" do
    found =
      for file <- Path.wildcard(Path.join(@roles, "*/tasks/*.yml")),
          task <-
            unguarded(YamlElixir.read_from_file!(file), Path.relative_to(file, @roles), false),
          do: task

    assert found == []
  end
end
