defmodule Lagrange.Product.UpgradeGateTest do
  @moduledoc "What a pin bump adds to a product's gates."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  alias Lagrange.Product.Upgrade

  @tag scenario: "platform/FR-105/S5"
  test "a pin bump puts the restated-deps check in the precommit gate" do
    igniter =
      test_project(files: %{".gatehouse.exs" => "[gates: [precommit: [:compile]]]\n"})
      |> Upgrade.gate_restated_deps()

    assert igniter.rewrite |> Rewrite.source!(".gatehouse.exs") |> Rewrite.Source.get(:content) =~
             ~s({:"restated deps", LagrangeGen.RestatedDeps.Check})

    igniter
    |> apply_igniter!()
    |> Upgrade.gate_restated_deps()
    |> assert_unchanged()

    test_project()
    |> Upgrade.gate_restated_deps()
    |> assert_unchanged()
  end
end
