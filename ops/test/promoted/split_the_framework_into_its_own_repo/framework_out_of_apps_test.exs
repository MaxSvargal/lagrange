defmodule Axonn.Promoted.SplitTheFrameworkIntoItsOwnRepo.FrameworkOutOfAppsTest do
  @moduledoc """
  Promoted out of the archived change split-the-framework-into-its-own-repo.

  `platform/FR-055/S1` -- the framework and platform lists name only packages.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)

  @tag scenario: "platform/FR-055/S1"
  test "no framework or platform path is outside packages" do
    {config, _} = Code.eval_file(Path.join(@root, "ops/layers.exs"))

    outside =
      for role <- [:framework, :platform],
          path <- Keyword.get(config.layers, role, []),
          not String.starts_with?(path, "packages/"),
          do: {role, path}

    assert outside == []
  end
end
