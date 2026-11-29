defmodule Gatehouse.Tests.ClosureTriggersTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.{Closure, Settings}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @repo Path.expand("../../../../..", __DIR__)
  @section [
    sources: ["packages/*/lib/**/*.ex"],
    tests: ["packages/*/test/**/*_test.exs"],
    globals: ["mix.lock"],
    app_depth: 2
  ]

  defp put(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp graph(root, section \\ @section),
    do: Closure.build(root, settings: Settings.build(root, section), ports: %{})

  defp test_file(name, body) do
    """
    defmodule #{name}Test do
      use ExUnit.Case
      test "it", do: #{body}
    end
    """
  end

  @tag scenario: "testing/FR-001/S4"
  test "testing/FR-001/S4 a module only the helper calls reselects that app's tests alone", %{
    tmp_dir: root
  } do
    put(root, "mix.lock", "%{}\n")
    put(root, "packages/kit/lib/kit.ex", "defmodule Kit do\n  def start, do: :ok\nend\n")
    put(root, "packages/a/test/test_helper.exs", "Kit.start()\nExUnit.start()\n")
    put(root, "packages/a/test/a_test.exs", test_file("A", "assert(true)"))
    put(root, "packages/b/test/test_helper.exs", "ExUnit.start()\n")
    put(root, "packages/b/test/b_test.exs", test_file("B", "assert(true)"))

    graph = graph(root)

    assert [{"packages/a/test/a_test.exs", "packages/kit/lib/kit.ex"}] ==
             Closure.affected_in(graph, ["packages/kit/lib/kit.ex"])

    before = Closure.keys_in(graph, graph.tests)
    put(root, "packages/kit/lib/kit.ex", "defmodule Kit do\n  def start, do: :changed\nend\n")
    later = Closure.keys_in(graph(root), graph.tests)

    assert before["packages/a/test/a_test.exs"] != later["packages/a/test/a_test.exs"]
    assert before["packages/b/test/b_test.exs"] == later["packages/b/test/b_test.exs"]
  end

  @tag scenario: "testing/FR-001/S5"
  test "testing/FR-001/S5 the lane table and tier registry select every test file", %{
    tmp_dir: root
  } do
    {config, _} = Code.eval_file(Path.join(@repo, ".gatehouse.exs"))
    section = Keyword.fetch!(config, :tests)

    triggers = [
      "ops/lib/lanes.ex",
      "packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex",
      "ops/tiers.exs"
    ]

    for file <- ["mix.lock" | triggers], do: put(root, file, "# #{file}\n")
    put(root, "packages/a/test/a_test.exs", test_file("A", "assert(true)"))
    put(root, "ops/test/b_test.exs", test_file("B", "assert(true)"))

    graph = Closure.build(root, settings: Settings.build(root, section), ports: %{})

    for trigger <- triggers do
      assert ["ops/test/b_test.exs", "packages/a/test/a_test.exs"] ==
               graph |> Closure.affected_in([trigger]) |> Enum.map(&elem(&1, 0)),
             trigger
    end
  end

  @tag scenario: "testing/FR-001/S6"
  test "testing/FR-001/S6 a .gatehouse.exs edit outside tests: moves only the files that read it",
       %{tmp_dir: root} do
    config = fn tests, memory ->
      inspect(tests: tests, memory: [baseline: memory])
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    put(root, "mix.lock", "%{}\n")
    put(root, ".gatehouse.exs", config.(@section, "a.tsv"))

    put(
      root,
      "packages/a/test/a_test.exs",
      test_file("A", ~s{assert(File.read!(".gatehouse.exs"))})
    )

    put(root, "packages/b/test/b_test.exs", test_file("B", "assert(true)"))

    keys = fn ->
      graph = graph(root, Gatehouse.Config.section(:tests, root))
      Closure.keys_in(graph, graph.tests)
    end

    before = keys.()
    put(root, ".gatehouse.exs", config.(@section, "b.tsv"))
    outside = keys.()

    assert before["packages/a/test/a_test.exs"] != outside["packages/a/test/a_test.exs"]
    assert before["packages/b/test/b_test.exs"] == outside["packages/b/test/b_test.exs"]

    assert [{"packages/a/test/a_test.exs", ".gatehouse.exs"}] ==
             Closure.affected_in(graph(root), [".gatehouse.exs"])

    put(root, ".gatehouse.exs", config.(Keyword.put(@section, :serial_tags, [:slow]), "b.tsv"))
    inside = keys.()

    assert outside["packages/b/test/b_test.exs"] != inside["packages/b/test/b_test.exs"]
  end
end
