defmodule Gatehouse.CodeLinks.DeclaredTest do
  @moduledoc """
  `testing/FR-12204`: a finder links to the modules its literal query names,
  and a string of the code to the task, step, module or template it names.
  """
  # protects: testing/FR-12204, a module run by its name leaves its tests unselected
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinks
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Closure

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The tests of the fixture are compiled with its library, so one compile records both.
  @project %{
    ".gitignore" => "_build/\n",
    ".gatehouse.exs" => """
    [
      tests: [
        sources: ["lib/**/*.ex"],
        tests: ["test/**/*_test.ex"],
        store: "fx-test-passes"
      ]
    ]
    """,
    "mix.exs" => """
    defmodule Scratch.MixProject do
      use Mix.Project

      def project,
        do: [app: :scratch, version: "0.1.0", deps: [], elixirc_paths: ["lib", "test"]]
    end
    """
  }

  defp graph!(root, files) do
    GitFixture.repo!(root, Map.merge(@project, files))

    env = [
      {"MIX_ENV", "test"},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil}
    ]

    assert {_out, 0} = CodeLinks.compile(["mix", "compile"], root: root, cd: root, env: env)
    graph = Closure.build(root, mode: :node).links
    assert graph.unrecorded == MapSet.new()
    graph
  end

  defp module(name, body), do: "defmodule #{name} do\n#{body}\nend\n"
  defp task(name), do: module("Mix.Tasks.#{name}", "use Mix.Task\ndef run(_), do: :ok")
  defp links(graph, node), do: Map.get(graph.links, node, %{})

  defp declared(graph, path, module, name) do
    for {to, [:declared]} <- links(graph, {path, {:fun, [module], name}}), do: to
  end

  # The library files a test file reaches.
  defp reached(graph, test) do
    for {path, _} <- reached(graph, [{:source, test}], MapSet.new()),
        is_binary(path),
        String.starts_with?(path, "lib/"),
        uniq: true,
        do: path
  end

  defp reached(_graph, [], seen), do: seen

  defp reached(graph, [node | rest], seen) do
    next = for {to, _} <- links(graph, node), to not in seen, do: to
    reached(graph, next ++ rest, MapSet.put(seen, node))
  end

  @finder """
  Module.register_attribute(__MODULE__, :gatehouse_finder, persist: true)
  @gatehouse_finder {:modules, 1}
  def modules(_query), do: for({m, _} <- :code.all_loaded(), do: m)
  def others(_query), do: []
  def own, do: modules(exports: {:__routes__, 0})
  """

  @tag scenario: "testing/FR-12204/S1"
  test "testing/FR-12204/S1 a finder links to the modules its query names and to no other",
       %{tmp_dir: root} do
    graph =
      graph!(root, %{
        "lib/finder.ex" => module("Finder", @finder),
        "lib/a.ex" =>
          module("A", """
          def routers, do: Finder.modules(exports: {:__routes__, 0})
          def ports, do: Finder.modules(behaviour: Port1)
          def named, do: Finder.modules(exports: {:__routes__, 0}, named: ".Router")
          def asked(query), do: Finder.modules(query)
          def unmarked, do: Finder.others(exports: {:__routes__, 0})
          """),
        "lib/port.ex" => module("Port1", "@callback go() :: term()"),
        "lib/one.ex" => module("One", "def __routes__, do: []"),
        "lib/two.ex" =>
          module("Two", "@behaviour Port1\ndef __routes__, do: []\ndef go, do: :ok"),
        "lib/three.ex" =>
          module(
            "Three",
            "def __routes__(_), do: __routes__()\ndefp __routes__, do: []\ndef go, do: :ok"
          )
      })

    routers = [{"lib/one.ex", {:all, [:One]}}, {"lib/two.ex", {:all, [:Two]}}]
    assert Enum.sort(declared(graph, "lib/a.ex", :A, :routers)) == routers
    assert Enum.sort(declared(graph, "lib/finder.ex", :Finder, :own)) == routers
    assert Enum.sort(declared(graph, "lib/a.ex", :A, :named)) == routers
    assert declared(graph, "lib/a.ex", :A, :ports) == [{"lib/two.ex", {:all, [:Two]}}]
    assert declared(graph, "lib/a.ex", :A, :asked) == []
    assert declared(graph, "lib/a.ex", :A, :unmarked) == []

    # What the finder lists is followed by its callers; a query only the run knows is not.
    assert graph.unresolved == ["lib/a.ex:5: A.asked/1 calls Finder.modules/1"]
  end

  @tag scenario: "testing/FR-12204/S2"
  test "testing/FR-12204/S2 a step run by its name reaches its task and not the others of the table",
       %{tmp_dir: root} do
    graph =
      graph!(root, %{
        "lib/table.ex" =>
          module("Table", """
          def steps, do: [step("one", "First", run: task("fx.x")), %{name: "two", run: task("fx.y")}]
          def listed, do: [{:three, {:mix, ["fx.z", "--check"]}, []}]
          def run(name), do: Enum.find(steps(), &(&1.name == name)).run.()
          defp step(name, title, opts), do: Map.new([name: name, title: title] ++ opts)
          defp task(name), do: fn -> Mix.Task.rerun(name) end
          """),
        "lib/x.ex" => task("Fx.X"),
        "lib/y.ex" => task("Fx.Y"),
        "lib/z.ex" => task("Fx.Z"),
        "test/find_test.ex" => module("FindTest", ~S|def run, do: Table.run("one")|),
        "test/step_test.ex" =>
          module(
            "StepTest",
            ~S|def run, do: {Table, Mix.Task.run("gatehouse.step", ["two,three"])}|
          ),
        "test/task_test.ex" => module("TaskTest", ~S|def run, do: ["fx.z", Table]|),
        "test/table_test.ex" =>
          module("TableTest", "def run, do: Table.steps() ++ Table.listed()")
      })

    assert Enum.sort(reached(graph, "test/find_test.ex")) == ["lib/table.ex", "lib/x.ex"]

    assert Enum.sort(reached(graph, "test/step_test.ex")) == [
             "lib/table.ex",
             "lib/y.ex",
             "lib/z.ex"
           ]

    assert Enum.sort(reached(graph, "test/task_test.ex")) == ["lib/table.ex", "lib/z.ex"]
    assert reached(graph, "test/table_test.ex") == ["lib/table.ex"]
  end

  test "a library's string links to a task where the code runs it", %{tmp_dir: root} do
    graph =
      graph!(root, %{
        "lib/x.ex" => task("Fx.X"),
        "lib/runs.ex" => module("Runs", ~S|def go(name \\ "fx.x"), do: Mix.Task.run(name)|),
        "lib/shells.ex" => module("Shells", "def go(args), do: ~w(mix fx.x) ++ args"),
        "lib/lists.ex" => module("Lists", ~S'def go(args), do: ["mix", "fx.x" | args]'),
        "lib/names.ex" => module("Names", ~S|def go, do: "fx.x"|),
        "lib/kinds.ex" => module("Kinds", ~S'def go(["mix", "fx.x" | _]), do: Mix.Task.run("fx")')
      })

    task = {"lib/x.ex", {:all, [:Mix, :Tasks, :Fx, :X]}}

    linked =
      for {path, name} <- [
            runs: :Runs,
            shells: :Shells,
            lists: :Lists,
            names: :Names,
            kinds: :Kinds
          ],
          is_map_key(links(graph, {"lib/#{path}.ex", {:fun, [name], :go}}), task),
          do: path

    assert linked == [:runs, :shells, :lists]
  end

  @tag scenario: "testing/FR-12204/S3"
  test "testing/FR-12204/S3 a generator reaches the functions its template calls", %{
    tmp_dir: root
  } do
    graph =
      graph!(root, %{
        "lib/installer.ex" => module("Installer", "def run(_), do: :ok\ndef other, do: :ok"),
        "lib/gen.ex" =>
          module("Gen", ~S|def run, do: Path.join(:code.priv_dir(:scratch), "templates/ext")|),
        "priv/templates/ext/install.ex" =>
          "defmodule <%= @module %>.Install do\n  def run(igniter), do: Installer.run(igniter)\nend\n",
        "priv/templates/ext/readme.md" => "Installer.other/0\n",
        "test/gen_test.ex" => module("GenTest", "def run, do: Gen.run()"),
        "test/other_test.ex" => module("OtherTest", ~S|def run, do: "Installer"|),
        "lib/fx/x.ex" => module("Fx.X", "def run, do: :ok"),
        "lib/fx/y.ex" => module("Fx.Y", "def run, do: :ok"),
        "test/source_test.ex" =>
          module("SourceTest", ~S|def run, do: "defmodule Z do\n  use Fx.X\nend\n"|)
      })

    template = {"priv/templates/ext/install.ex", :file}
    assert links(graph, {"lib/gen.ex", {:fun, [:Gen], :run}})[template] == [:source]

    assert links(graph, template) == %{
             {"lib/installer.ex", {:fun, [:Installer], :run}} => [:source]
           }

    assert Enum.sort(reached(graph, "test/gen_test.ex")) == ["lib/gen.ex", "lib/installer.ex"]

    # A whole module name in a string of a test file.
    assert reached(graph, "test/other_test.ex") == ["lib/installer.ex"]

    # The source of a module that the test file compiles.
    assert reached(graph, "test/source_test.ex") == ["lib/fx/x.ex"]
  end
end
