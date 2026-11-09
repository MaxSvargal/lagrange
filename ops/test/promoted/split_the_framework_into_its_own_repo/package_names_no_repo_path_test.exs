defmodule Axonn.Promoted.SplitTheFrameworkIntoItsOwnRepo.PackageNamesNoRepoPathTest do
  @moduledoc """
  Promoted out of the archived change split-the-framework-into-its-own-repo.

  `platform/FR-056/S2` -- no package source names a path of this repository.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @root Path.expand("../../../..", __DIR__)

  @tag scenario: "platform/FR-056/S2"
  test "package source names no apps path" do
    naming =
      for file <- Path.wildcard(Path.join(@root, "packages/*/lib/**/*.ex")),
          {line, n} <- Enum.with_index(File.stream!(file), 1),
          line =~ ~r/"(?!\/)[^"]*\bapps\/[a-z_*]/,
          do: "#{Path.relative_to(file, @root)}:#{n}"

    assert naming == []
  end
end
