# protects: testing/FR-1100/S4 S5 - a setup that ignores its context and calls a listed builder is flagged, one that reads the test's context is not
defmodule LagrangeGen.TestHygieneSetupTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.TestHygiene

  @root Path.expand("../../../..", __DIR__)
  @builders [{MyApp.Tree, :render}]

  @rebuilds """
  defmodule TreeTest do
    use ExUnit.Case

    setup do
      tree = MyApp.Tree.render()
      {:ok, tree: tree}
    end
  end
  """

  @needs_context """
  defmodule TreeTest do
    use ExUnit.Case

    setup tags do
      {:ok, tree: MyApp.Tree.render(tags.tmp_dir)}
    end
  end
  """

  @ignores_context """
  defmodule TreeTest do
    use ExUnit.Case
    alias MyApp.Tree

    setup _context do
      {:ok, tree: Tree.render()}
    end

    setup %{tmp_dir: _dir} = ctx do
      {:ok, other: Tree.render()}
    end
  end
  """

  defp findings(source, builders \\ @builders),
    do: TestHygiene.findings(source, [:setup_rebuilds], builders: builders)

  @tag scenario: "testing/FR-1100/S4"
  test "a setup that takes no context and calls a listed builder is flagged, naming Fixtures.once/2" do
    assert [%{line: 5, rule: :setup_rebuilds, instead: instead, hint: hint}] = findings(@rebuilds)
    assert instead =~ "Fixtures.once/2"
    assert hint =~ "setup_all"
    assert findings(@rebuilds, []) == []
    assert findings(@rebuilds, [{MyApp.Tree, :other}]) == []
  end

  @tag scenario: "testing/FR-1100/S4"
  test "a setup that ignores the context it takes is flagged, through the module's alias" do
    assert [%{line: 6}, %{line: 10}] = findings(@ignores_context)
  end

  @tag scenario: "testing/FR-1100/S5"
  test "a setup that builds from the test's context is not flagged" do
    assert findings(@needs_context) == []
  end

  test "every builder .gatehouse.exs lists is a function some module of the repository defines" do
    assert real?({LagrangeTestKit.Fixtures, :once})
    refute real?({LagrangeTestKit.Fixtures, :no_such_builder})

    for builder <- TestHygiene.fixture_builders(@root),
        do: assert(real?(builder), "fixture_builders: #{inspect(builder)} is defined nowhere")
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "fixture_builders/1 reads tests: [fixture_builders:] and is empty without it", %{
    tmp_dir: dir
  } do
    config = Path.join(dir, ".gatehouse.exs")
    assert TestHygiene.fixture_builders(dir) == []
    File.write!(config, "[tests: [serial_tags: []]]")
    assert TestHygiene.fixture_builders(dir) == []

    File.write!(config, "[tests: [fixture_builders: [{MyApp.Tree, :render}, :not_a_pair]]]")
    File.touch!(config, System.os_time(:second) + 5)
    assert TestHygiene.fixture_builders(dir) == [{MyApp.Tree, :render}]
  end

  # A `defmodule` of the builder's module, in a file of the repository's
  # packages or ops, that defines the builder's function.
  defp real?({module, fun}) do
    name = inspect(module)

    ["packages/*/{lib,test,test_kit}/**/*.{ex,exs}", "ops/{lib,test}/**/*.{ex,exs}"]
    |> Enum.flat_map(&Path.wildcard(Path.join(@root, &1)))
    |> Enum.any?(fn path ->
      source = File.read!(path)

      String.contains?(source, "defmodule #{name} do") and
        Regex.match?(~r/^\s*def\s+#{fun}\b/m, source)
    end)
  end
end
