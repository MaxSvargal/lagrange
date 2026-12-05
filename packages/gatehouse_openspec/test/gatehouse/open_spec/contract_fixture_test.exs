defmodule Gatehouse.OpenSpec.ContractFixtureTest do
  use ExUnit.Case, async: true
  # guards: lib/
  # guards: ./mix.exs

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ScenarioLinks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "the package names no product and depends at runtime only on gatehouse and a YAML parser" do
    package = Path.expand("../../..", __DIR__)
    files = [Path.join(package, "mix.exs") | Path.wildcard(Path.join(package, "lib/**/*.ex"))]

    for file <- files do
      # verification/FR-058 itself names the `packages/<name>/lib` path a draft may not cite.
      text = String.replace(File.read!(file), ~r/^  @package_lib .*$/m, "")

      refute text =~ ~r/\b(?:Axonn|LagrangeWeb)\b|\bOps\.|\b(?:apps|packages|ops)\//,
             file
    end

    runtime =
      for [dep, name] <-
            Regex.scan(
              ~r/\{:(\w+),[^}]*\}/,
              package
              |> Path.join("mix.exs")
              |> File.read!()
              |> String.split("defp deps")
              |> List.last()
            ),
          not (dep =~ ~r/only: |runtime: false/),
          do: name

    assert runtime == ["gatehouse", "yaml_elixir"]
  end

  test "an unlinked scenario is found in a fixture project", %{tmp_dir: root} do
    config(root,
      root: "openspec",
      trees: ["apps"],
      source_dirs: ["lib"],
      unlinked: "unlinked.baseline"
    )

    put(root, "unlinked.baseline", "")

    put(root, "openspec/specs/fixture-shop/spec.md", """
    ## Requirements

    ### Requirement: `fixture-shop/FR-001` — a basket holds items

    The basket SHALL hold items.

    #### Scenario: unlinked {#fixture-shop/FR-001/S1}
    - **WHEN** nothing
    - **THEN** nothing

    #### Scenario: linked {#fixture-shop/FR-001/S2}
    - **WHEN** nothing
    - **THEN** nothing
    """)

    put(root, "apps/shop/test/basket_test.exs", """
    defmodule Shop.BasketTest do
      use ExUnit.Case, async: true

      @tag scenario: "fixture-shop/FR-001/S2"
      test "linked", do: assert(true)
    end
    """)

    messages = for f <- ScenarioLinks.findings(root), do: f.message

    assert Enum.count(messages, &(&1 =~ "fixture-shop/FR-001/S1")) == 1
    refute Enum.any?(messages, &(&1 =~ "fixture-shop/FR-001/S2"))
  end
end
