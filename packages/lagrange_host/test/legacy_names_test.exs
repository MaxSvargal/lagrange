defmodule LagrangeHost.LegacyNamesTest do
  @moduledoc "`deployment/FR-093/S3`: a task that moves an old name aside skips a host whose product owns that name."
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)
  @window "window: the old-name links and units a converge removes"
  @guard "not in ([lagrange_product]"

  defp rows do
    for line <- File.read!(Path.join(@root, "ops/baselines/old_names.tsv")) |> String.split("\n"),
        [glob, regex, @window | _] <- [String.split(line, "\t")],
        String.contains?(glob, "/roles/"),
        do: {glob, Regex.compile!(regex)}
  end

  defp guarded?(task),
    do: task |> Map.get("when", []) |> List.wrap() |> Enum.any?(&String.contains?(&1, @guard))

  defp unguarded(tasks, regex, inherited) when is_list(tasks) do
    Enum.flat_map(tasks, fn task ->
      guard = inherited or guarded?(task)

      case task do
        %{"block" => block} ->
          unguarded(block, regex, guard)

        _ ->
          body = task |> Map.drop(["name", "when"]) |> inspect()
          if body =~ regex and not guard, do: [task["name"]], else: []
      end
    end)
  end

  defp unguarded(_, _, _), do: []

  @tag scenario: "deployment/FR-093/S3"
  test "each role task that moves an old name aside skips a host whose product owns it" do
    rows = rows()
    assert rows != []

    found =
      for {glob, regex} <- rows,
          file <- Path.wildcard(Path.join(@root, glob)),
          name <- unguarded(YamlElixir.read_from_file!(file), regex, false),
          do: "#{glob}: #{name}"

    assert found == []
  end
end
