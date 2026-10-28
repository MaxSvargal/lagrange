defmodule Axonn.Promoted.SplitTheFrameworkIntoItsOwnRepo.PackageTreeClosedTest do
  @moduledoc """
  Promoted out of the archived change split-the-framework-into-its-own-repo.

  `platform/FR-056/S1` -- every package path dependency stays in packages.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @product_apps ~w(axonn axonn_web axonn_admin reelsberry)

  @tag scenario: "platform/FR-056/S1"
  test "every package path dependency resolves under packages and none is a product app" do
    tree = Path.join(@root, "packages")

    for mix <- Path.wildcard(Path.join(tree, "*/mix.exs")) do
      source = File.read!(mix)
      dir = Path.dirname(mix)
      name = Path.relative_to(mix, @root)

      for [_, path] <- Regex.scan(~r/path:\s*"([^"]+)"/, source) do
        assert String.starts_with?(Path.expand(path, dir), tree <> "/"), "#{name}: #{path}"
      end

      deps = for [_, dep] <- Regex.scan(~r/\{:([a-z_]+),/, source), do: dep
      assert Enum.filter(deps, &(&1 in @product_apps)) == [], name
      refute source =~ "in_umbrella", name
    end
  end
end
