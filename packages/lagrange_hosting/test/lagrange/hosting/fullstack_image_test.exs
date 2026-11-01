defmodule Lagrange.Hosting.FullstackImageTest do
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.FullstackImage

  test "the image carries the product's name" do
    assert FullstackImage.image() =~
             ~r/\A#{Lagrange.Config.product_slug()}-sandbox-fullstack:[0-9a-f]{12}\z/
  end

  test "the recipe is read under the project the package is compiled into" do
    root = Path.dirname(Mix.Project.deps_path())

    assert FullstackImage.root() == root
    assert Enum.all?(FullstackImage.bake_inputs(), &String.starts_with?(&1, root <> "/docker/"))

    assert FullstackImage.dockerfile?() ==
             File.regular?(Path.join(root, FullstackImage.dockerfile()))
  end
end
