defmodule Axonn.Promoted.SplitTheFrameworkIntoItsOwnRepo.PackageOwnsItsDataTest do
  @moduledoc """
  Promoted out of the archived change split-the-framework-into-its-own-repo.

  `platform/FR-055/S2` -- a framework or platform resource's migrations live in its package.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @root Path.expand("../../../..", __DIR__)

  defp packages do
    for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
        do: mix |> Path.dirname() |> Path.basename()
  end

  defp owners do
    for package <- packages(),
        file <- Path.wildcard(Path.join([@root, "packages", package, "lib/**/*.ex"])),
        [_, table] <- Regex.scan(~r/table[\s(]+"([a-z_]+)"/, File.read!(file)),
        reduce: %{} do
      acc -> Map.update(acc, table, [package], &Enum.uniq([package | &1]))
    end
  end

  @tag scenario: "platform/FR-055/S2"
  test "no package's migration touches a table another package's resource owns" do
    owners = owners()

    touching =
      for package <- packages(),
          file <-
            Path.wildcard(Path.join([@root, "packages", package, "priv/repo/migrations/*.exs"])),
          [_, table] <-
            Regex.scan(
              ~r/(?:create|alter|create_if_not_exists)\s+table\(:([a-z_]+)/,
              File.read!(file)
            ),
          owned_by = Map.get(owners, table, []),
          owned_by != [] and package not in owned_by,
          uniq: true,
          do: "#{Path.relative_to(file, @root)}: #{table} (#{Enum.join(owned_by, ", ")})"

    assert touching == []
  end
end
