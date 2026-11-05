defmodule Lagrange.Product.UpgradeGateEncapsulatedTest do
  @moduledoc "The upgrader adds the encapsulated-libraries step to a product's precommit gate (`platform/FR-132`)."
  use ExUnit.Case, async: true

  import Igniter.Test

  alias Lagrange.Product.Upgrade

  @entry ~s|{:"encapsulated libraries", LagrangeGen.Encapsulated.Check}|

  @tag subject: "Lagrange.Product.Upgrade.gate_encapsulated/appends-the-step-once"
  test "the step is appended once to precommit and a product without gates is left alone" do
    igniter =
      test_project(files: %{".gatehouse.exs" => "[gates: [precommit: [:compile]]]\n"})
      |> Upgrade.gate_encapsulated()

    assert_has_patch(igniter, ".gatehouse.exs", """
    - |[gates: [precommit: [:compile]]]
    + |[gates: [precommit: [:compile, #{@entry}]]]
    """)

    igniter
    |> apply_igniter!()
    |> Upgrade.gate_encapsulated()
    |> assert_unchanged()

    test_project() |> Upgrade.gate_encapsulated() |> assert_unchanged()
  end
end
