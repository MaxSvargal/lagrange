defmodule Axonn.Promoted.SplitTheFrameworkIntoItsOwnRepo.FrameworkNameTest do
  @moduledoc """
  Promoted out of the archived change split-the-framework-into-its-own-repo.

  `platform/FR-057/S1` -- no package is named after the product.
  `platform/FR-057/S2` -- no package source names a product module.
  """
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @root Path.expand("../../../..", __DIR__)

  @tag scenario: "platform/FR-057/S1"
  test "no Mix package or OTP app under packages starts with axonn_" do
    named =
      for mix <- Path.wildcard(Path.join(@root, "packages/*/mix.exs")),
          app = Regex.run(~r/app:\s*:([a-z_]+)/, File.read!(mix), capture: :all_but_first),
          name <- [mix |> Path.dirname() |> Path.basename() | List.wrap(app)],
          String.starts_with?(name, "axonn_"),
          uniq: true,
          do: name

    assert named == []
  end

  @tag scenario: "platform/FR-057/S2"
  test "no package source names a module in the product's namespaces" do
    naming =
      for file <- Path.wildcard(Path.join(@root, "packages/*/lib/**/*.{ex,exs}")),
          File.read!(file) =~ ~r/(?<![\w-])Axonn(Web|AdminWeb)?(?![\w-])/,
          do: Path.relative_to(file, @root)

    assert naming == []
  end
end
