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

  @tag subject: "testing/FR-1009/S3"
  test "a pin bump starts the test, precommit and prepush aliases with the fetch" do
    mix_exs = """
    defmodule Test.MixProject do
      use Mix.Project

      def project do
        [
          app: :test,
          version: "0.1.0",
          deps: [],
          aliases: [precommit: "gatehouse.run precommit", prepush: ["gatehouse.run prepush"]]
        ]
      end
    end
    """

    igniter = test_project(files: %{"mix.exs" => mix_exs}) |> Upgrade.fetch_locked()
    content = igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)

    for name <- ~w(test precommit prepush),
        do: assert(content =~ ~r/#{name}: \[&fetch_locked\/1,/)

    assert content =~ ~s(precommit: [&fetch_locked/1, "gatehouse.run precommit"])
    assert content =~ "defp fetch_locked(_args) do"
    assert {:ok, _ast} = Code.string_to_quoted(content)

    igniter
    |> apply_igniter!()
    |> Upgrade.fetch_locked()
    |> assert_unchanged()
  end
end
