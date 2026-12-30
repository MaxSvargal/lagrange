defmodule Gatehouse.CodeLinks.GraphTest do
  @moduledoc """
  `testing/FR-12203`: each link of the graph names what gave it.
  `testing/FR-12205`: a file the compiler left no record of is widened alone.
  """
  # protects: testing/FR-12203, testing/FR-12205, a lost link leaves a test unselected
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinks
  alias Gatehouse.CodeLinks.Record
  alias Gatehouse.Config
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store
  alias Mix.Tasks.Gatehouse.Reach, as: ReachTask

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

  @test_a "test/a_test.ex"

  defp project!(root, files) do
    GitFixture.repo!(root, Map.merge(@project, files))
    compile!(root)
  end

  defp compile!(root, cd \\ nil) do
    env = [
      {"MIX_ENV", "test"},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil}
    ]

    assert {_out, 0} = CodeLinks.compile(["mix", "compile"], root: root, cd: cd || root, env: env)
    root
  end

  defp closure(root, opts \\ []),
    do: Closure.build(root, Keyword.merge([mode: :node, ports: %{}], opts))

  defp links(graph, node), do: Map.get(graph.links, node, %{})

  defp explained(root, closure) do
    assert {:run, %{tests: [@test_a]}} =
             Affected.select(root, ["--since", "HEAD", "--explain"], graph: closure, shared: nil)

    printed()
  end

  defp printed do
    receive do
      {:mix_shell, :info, [line]} -> [line | printed()]
    after
      0 -> []
    end
  end

  defp reach(root, flag) do
    Config.with_scoped(:root, root, fn -> ReachTask.run([flag]) end)
    printed()
  end

  defp module(name, body), do: "defmodule #{name} do\n#{body}\nend\n"

  @tag scenario: "testing/FR-12203/S1"
  test "testing/FR-12203/S1 the chain from the test to the changed function names each source",
       %{tmp_dir: root} do
    project!(root, %{
      "lib/a.ex" => module("A", "def one, do: Finder.modules(behaviour: Port)"),
      "lib/b.ex" => module("B", "def run, do: :ok"),
      @test_a => module("ATest", "def run, do: A.one()")
    })

    GitFixture.put!(root, "lib/b.ex", module("B", "def run, do: :changed"))
    compile!(root)
    given = [{{A, {:one, 0}}, {B, :all}, :declared}]

    assert explained(root, closure(root, ports: %{A => B}, links: given)) == [
             "1 of 1 test files selected",
             "  test/a_test.ex  <- lib/b.ex: B.run",
             "    test/a_test.ex -> test/a_test.ex: ATest.run  compiler",
             "    test/a_test.ex: ATest.run -> lib/a.ex: A.one  compiler",
             "    lib/a.ex: A.one -> lib/b.ex: B  declared",
             "    lib/b.ex: B -> lib/b.ex: B.run  compiler"
           ]
  end

  test "a guards line in a recorded test links the files under the path it names",
       %{tmp_dir: root} do
    project!(root, %{
      "lib/a.ex" => module("A", "def one, do: :ok"),
      "priv/skills/lead/tools.md" => "Tools.\n",
      @test_a => "# guards: priv/skills\n" <> module("ATest", "def run, do: A.one()")
    })

    GitFixture.put!(root, "priv/skills/lead/tools.md", "Changed.\n")

    assert Closure.affected_in(closure(root), ["priv/skills/lead/tools.md"]) == [
             {@test_a, "priv/skills/lead/tools.md"}
           ]
  end

  @tag scenario: "testing/FR-12203/S2"
  test "testing/FR-12203/S2 a link two sources give is one link with both", %{tmp_dir: root} do
    project!(root, %{
      "lib/a.ex" => module("A", "def one, do: B.run()"),
      "lib/b.ex" => module("B", "def run, do: :ok")
    })

    given = [{{A, {:one, 0}}, {B, {:run, 0}}, :recorded}]

    assert links(closure(root, links: given).links, {"lib/a.ex", {:fun, [:A], :one}}) ==
             %{
               {"lib/a.ex", {:body, [:A]}} => [:compiler],
               {"lib/b.ex", {:fun, [:B], :run}} => [:compiler, :recorded]
             }
  end

  @tag scenario: "testing/FR-12205/S1"
  test "testing/FR-12205/S1 a file with no record is widened alone and named", %{tmp_dir: root} do
    called = "def run, do: :ok\ndef other, do: :ok"

    project!(root, %{
      "lib/a.ex" => module("A", "def go, do: B.go()\ndef other, do: D.run()"),
      "lib/b.ex" => module("B", "def go, do: C.go()\ndef other, do: D.run()"),
      "lib/c.ex" => module("C", "def go, do: :ok\ndef other, do: E.run()"),
      "lib/d.ex" => module("D", called),
      "lib/e.ex" => module("E", called),
      @test_a => module("ATest", "def run, do: A.go()")
    })

    # Its record is of another text.
    GitFixture.put!(root, "lib/b.ex", File.read!(Path.join(root, "lib/b.ex")) <> "# edited\n")
    GitFixture.commit!(root, "edited")
    GitFixture.put!(root, "lib/c.ex", module("C", "def go, do: E.run()\ndef other, do: E.run()"))
    compile_only_c!(root)

    closure = closure(root)
    graph = closure.links

    assert graph.unrecorded == MapSet.new(["lib/b.ex"])

    assert links(graph, {:source, "lib/b.ex"}) == %{
             {:module, "lib/b.ex"} => [:module],
             {"lib/b.ex", :top} => [:module],
             {"lib/b.ex", {:all, [:B]}} => [:module],
             {"lib/b.ex", {:body, [:B]}} => [:module],
             {"lib/b.ex", {:docs, [:B]}} => [:module, :source],
             {"lib/b.ex", {:fun, [:B], :go}} => [:module],
             {"lib/b.ex", {:fun, [:B], :other}} => [:module],
             {"lib/c.ex", {:all, [:C]}} => [:module],
             {"lib/d.ex", {:all, [:D]}} => [:module]
           }

    assert links(graph, {"lib/b.ex", {:fun, [:B], :go}}) == %{{:source, "lib/b.ex"} => [:module]}

    for {path, name, to} <- [
          {"lib/a.ex", :A, {"lib/b.ex", {:fun, [:B], :go}}},
          {"lib/c.ex", :C, {"lib/e.ex", {:fun, [:E], :run}}}
        ] do
      assert links(graph, {path, {:fun, [name], :go}}) ==
               %{{path, {:body, [name]}} => [:compiler], to => [:compiler]}
    end

    assert explained(root, closure) == [
             "1 of 1 test files selected",
             "  test/a_test.ex  <- lib/c.ex: C.go",
             "    test/a_test.ex -> test/a_test.ex: ATest.run  compiler",
             "    test/a_test.ex: ATest.run -> lib/a.ex: A.go  compiler",
             "    lib/a.ex: A.go -> lib/b.ex: B.go  compiler",
             "    lib/b.ex: B.go -> lib/b.ex  module (no compiler record)",
             "    lib/b.ex -> lib/c.ex: C  module (no compiler record)",
             "    lib/c.ex: C -> lib/c.ex: C.go  compiler"
           ]
  end

  test "a file with no record reaches what the code its macros write calls", %{tmp_dir: root} do
    project!(root, %{
      "lib/a.ex" => module("A", "require B\ndef go, do: B.go()"),
      "lib/b.ex" => module("B", "defmacro go, do: Writer.call()"),
      "lib/writer.ex" => module("Writer", "def call, do: quote(do: C.run())"),
      "lib/c.ex" => module("C", "def run, do: D.run()"),
      "lib/d.ex" => module("D", "def run, do: :ok"),
      "lib/e.ex" => module("E", "def run, do: :ok"),
      @test_a => module("ATest", "def run, do: A.go()")
    })

    GitFixture.put!(root, "lib/a.ex", File.read!(Path.join(root, "lib/a.ex")) <> "# edited\n")
    GitFixture.commit!(root, "edited")
    before = closure(root)
    assert before.links.unrecorded == MapSet.new(["lib/a.ex"])

    for {name, selected} <- [{"c", 1}, {"d", 1}, {"b", 1}, {"writer", 1}, {"e", 0}] do
      path = "lib/#{name}.ex"
      text = File.read!(Path.join(root, path))
      GitFixture.put!(root, path, String.replace(text, "run, do:", "run, do: 0 ||") <> "# edited")
      closure = closure(root)
      moved = Closure.key(root, @test_a, mode: :node, ports: %{}) != key(before, @test_a)

      assert {path, length(Closure.affected_in(closure, [path], base: "HEAD")), moved} ==
               {path, selected, selected == 1}

      assert {path, length(Closure.node_selection(before, {path, :file}))} == {path, selected}
      GitFixture.put!(root, path, text)
    end
  end

  test "a tree with no records has the selection of the module closure", %{tmp_dir: root} do
    tests =
      for name <- ~w(A B Kind Port Text E), do: {"test/#{String.downcase(name)}_test.ex", name}

    files = %{
      "lib/a.ex" => module("A", "require B\ndef go, do: B.go()"),
      "lib/b.ex" => module("B", "defmacro go, do: Writer.call()"),
      "lib/writer.ex" => module("Writer", "def call, do: quote(do: C.run())"),
      "lib/c.ex" => module("C", "def run, do: :ok"),
      "lib/kind.ex" => "defprotocol Kind do\ndef of(value)\nend\n",
      "lib/kinds.ex" => "defimpl Kind, for: C do\ndef of(_), do: Text\nend\n",
      "lib/port.ex" => module("Port", "def run, do: :ok"),
      "lib/impl.ex" => module("Impl", "def run, do: A.go()"),
      "lib/text.ex" => module("Text", "def run, do: File.read!(\"lib/note.txt\")"),
      "lib/note.txt" => "note",
      "lib/e.ex" => module("E", "def run, do: :ok"),
      "lib/far.ex" => module("Lib.Far", "def run, do: :ok"),
      "test/named_test.ex" => module("NamedTest", "def run, do: apply_in(\"Lib.Far\")")
    }

    GitFixture.repo!(
      root,
      Map.merge(@project, files)
      |> Map.merge(
        Map.new(tests, fn {path, name} ->
          {path, module(name <> "Test", "def run, do: #{name}")}
        end)
      )
    )

    opts = [ports: %{Port => Impl}]
    node = closure(root, opts)
    modules = closure(root, [mode: :module] ++ opts)
    assert MapSet.member?(node.links.unrecorded, "lib/a.ex")

    for path <- Map.keys(files) ++ Enum.map(tests, &elem(&1, 0)) do
      selected = modules |> Closure.affected_in([path]) |> Enum.map(&elem(&1, 0))
      assert {path, Closure.node_selection(node, {path, :file})} == {path, selected}

      assert {path, node |> Closure.affected_in([path]) |> Enum.map(&elem(&1, 0))} ==
               {path, selected}
    end
  end

  defp key(closure, test), do: closure |> Closure.keys_in([test]) |> Map.fetch!(test)

  # Compiles the tree as it was but for `lib/c.ex`, so the edited `lib/b.ex` keeps no record.
  defp compile_only_c!(root) do
    path = Path.join(root, "lib/b.ex")
    edited = File.read!(path)
    File.write!(path, String.replace(edited, "# edited\n", ""))
    compile!(root)
    File.write!(path, edited)
  end

  describe "a selection with no compile after the edit" do
    setup %{tmp_dir: root} do
      project!(root, %{
        "lib/a.ex" => module("A", "def one, do: 1\ndef two, do: 1"),
        "test/one_test.ex" => module("OneTest", "def run, do: A.one()"),
        "test/two_test.ex" => module("TwoTest", "def run, do: A.two()")
      })

      :ok
    end

    @select """
    alias Gatehouse.Tests.{Affected, Store}
    root = File.cwd!()
    for {test, cause} <- root |> Affected.graph(Store.default(root)) |> Affected.since("HEAD"),
        do: IO.puts(test <> " <- " <> cause)
    """

    # What a `GATEHOUSE_CLOSURE=node` run selects, as its own VM.
    defp selected(root) do
      ebin = Path.dirname(to_string(:code.which(CodeLinks)))

      {out, 0} =
        System.cmd("elixir", ["-pa", ebin, "-e", @select],
          cd: root,
          env: Gatehouse.Tests.ChildEnv.env([{"GATEHOUSE_CLOSURE", "node"}]),
          stderr_to_stdout: true
        )

      String.split(out, "\n", trim: true)
    end

    defp plain_compile!(root) do
      assert {_out, 0} =
               System.cmd("mix", ["compile"],
                 cd: root,
                 env: Gatehouse.Tests.ChildEnv.env([{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", nil}]),
                 stderr_to_stdout: true
               )
    end

    # Mix sees an edit in the second of its last compile by the size of the file alone.
    test "compiles the changed package and selects what reaches the function", %{tmp_dir: root} do
      GitFixture.put!(root, "lib/a.ex", module("A", "def one, do: 22\ndef two, do: 1"))
      assert selected(root) == ["test/one_test.ex <- lib/a.ex: A.one"]
    end

    test "compiles a project whose folder is shorter than `app_depth`", %{tmp_dir: root} do
      tool = Path.join(root, "tool")
      for dir <- ~w(lib test), do: File.rm_rf!(Path.join(root, dir))

      for {path, body} <- %{
            "tool/mix.exs" => @project["mix.exs"],
            "tool/lib/a.ex" => module("A", "def one, do: 1\ndef two, do: 1"),
            "tool/test/one_test.ex" => module("OneTest", "def run, do: A.one()"),
            "tool/test/two_test.ex" => module("TwoTest", "def run, do: A.two()"),
            ".gatehouse.exs" => """
            [
              tests: [
                sources: ["tool/lib/**/*.ex"],
                tests: ["tool/test/**/*_test.ex"],
                app_depth: 2,
                store: "fx-test-passes"
              ]
            ]
            """
          },
          do: GitFixture.put!(root, path, body)

      GitFixture.commit!(root, "a tool")
      compile!(root, tool)
      GitFixture.put!(root, "tool/lib/a.ex", module("A", "def one, do: 22\ndef two, do: 1"))
      assert selected(root) == ["tool/test/one_test.ex <- tool/lib/a.ex: A.one"]
    end

    test "compiles the package that uses a macro of the changed one", %{tmp_dir: root} do
      for dir <- ~w(lib test mix.exs), do: File.rm_rf!(Path.join(root, dir))
      gen = &module("Gen", "defmacro run, do: quote(do: Out.#{&1}())")

      project = fn app, deps ->
        """
        defmodule #{Macro.camelize(app)}.MixProject do
          use Mix.Project
          def project, do: [app: :#{app}, version: "0.1.0", deps: #{deps}, elixirc_paths: ["lib", "test"]]
        end
        """
      end

      for {path, body} <- %{
            "packages/one/mix.exs" => project.("one", "[]"),
            "packages/one/lib/gen.ex" => gen.("first"),
            "packages/one/lib/out.ex" => module("Out", "def first, do: 1\ndef second, do: 2"),
            "packages/two/mix.exs" => project.("two", "[{:one, path: \"../one\"}]"),
            "packages/two/lib/a.ex" => module("A", "require Gen\ndef one, do: Gen.run()"),
            "packages/two/lib/b.ex" => module("B", "def one, do: Out.second()"),
            "packages/two/test/a_test.ex" => module("ATest", "def run, do: A.one()"),
            ".gatehouse.exs" => """
            [
              tests: [
                sources: ["packages/*/lib/**/*.ex"],
                tests: ["packages/*/test/**/*_test.ex"],
                app_depth: 2,
                store: "fx-test-passes"
              ]
            ]
            """
          },
          do: GitFixture.put!(root, path, body)

      GitFixture.commit!(root, "two packages")
      for app <- ~w(one two), do: compile!(root, Path.join([root, "packages", app]))
      assert closure(root).links.unrecorded == MapSet.new()

      GitFixture.put!(root, "packages/one/lib/gen.ex", gen.("second"))
      links = closure(root, compile: true).links

      assert links.unrecorded == MapSet.new()

      assert links(links, {"packages/two/lib/a.ex", {:fun, [:A], :one}})
             |> Map.has_key?({"packages/one/lib/out.ex", {:fun, [:Out], :second}})
    end

    test "reads the links of a source an untraced compile has taken", %{tmp_dir: root} do
      GitFixture.put!(root, "lib/a.ex", module("A", "def one, do: 22\ndef two, do: 1"))
      plain_compile!(root)
      assert selected(root) == ["test/one_test.ex <- lib/a.ex: A.one"]
    end

    test "reads the links beside a case template an untraced compile has taken",
         %{tmp_dir: root} do
      GitFixture.put!(root, "lib/a.ex", module("A", "def one, do: 22\ndef two, do: 1"))
      GitFixture.put!(root, "lib/case.ex", module("Case", "use ExUnit.Case"))
      plain_compile!(root)
      assert selected(root) == ["test/one_test.ex <- lib/a.ex: A.one"]
    end

    test "keeps the module links of a source that does not load again", %{tmp_dir: root} do
      once = "if System.argv() == [\"lib/a.ex\"], do: raise(\"once\")"
      GitFixture.put!(root, "lib/a.ex", module("A", "def one, do: 22\ndef two, do: 1\n" <> once))
      plain_compile!(root)

      assert ["code links: " <> why | selected] = selected(root)
      assert why =~ "does not load"
      assert ["test/one_test.ex <- " <> _, "test/two_test.ex <- " <> _] = selected
    end

    test "keeps the module links of a source that does not compile", %{tmp_dir: root} do
      GitFixture.put!(root, "lib/a.ex", module("A", "def one, do: gone()\ndef two, do: 1"))

      assert ["code links: " <> why | selected] = selected(root)
      assert why =~ "does not compile"

      assert selected == [
               "test/one_test.ex <- lib/a.ex: A.one",
               "test/two_test.ex <- lib/a.ex: A.one"
             ]
    end
  end

  @tag scenario: "testing/FR-12205/S2"
  test "testing/FR-12205/S2 a place that lists modules or evaluates a text is listed and widens nothing",
       %{tmp_dir: root} do
    finds = &module("A", "def finds do\n#{&1}\nend")

    project!(root, %{
      "lib/a.ex" => finds.("for {m, _} <- :code.all_loaded(), m != B, do: m"),
      "lib/b.ex" => module("B", "def run, do: :ok"),
      "lib/c.ex" =>
        module("C", """
        def given(text), do: Code.eval_string(text)
        def literal, do: Code.eval_string("1 + 1")
        def modules(app), do: Application.spec(app, :modules)
        def version(app), do: Application.spec(app, :vsn)
        """),
      "lib/m.ex" =>
        module("M", "defmacro m(text), do: quote(do: Code.eval_string(unquote(text)))"),
      "lib/d.ex" => module("D", "require M\n@text \"1\"\nM.m(@text)\nCode.eval_string(@text)"),
      @test_a => module("ATest", "def run, do: A.finds()")
    })

    listed = [
      "lib/a.ex:3: A.finds/0 calls :code.all_loaded/0",
      "lib/c.ex:2: C.given/1 calls Code.eval_string/1",
      "lib/c.ex:4: C.modules/1 calls Application.spec/2",
      "lib/d.ex:5: the body of D calls Code.eval_string/1"
    ]

    assert reach(root, "--unresolved") == listed

    assert Enum.take(reach(root, "--stats"), -2) == [
             "files with no compiler record: 0",
             "unresolved places: 4"
           ]

    reached = fn ->
      reached(closure(root).links, [{:source, @test_a}], MapSet.new())
    end

    with_the_line = reached.()
    GitFixture.put!(root, "lib/a.ex", finds.("for m <- [], m != B, do: m"))
    compile!(root)
    assert reached.() == with_the_line
    assert {"lib/a.ex", {:fun, [:A], :finds}} in with_the_line
  end

  defp reached(_graph, [], seen), do: seen

  defp reached(graph, [node | rest], seen) do
    next = for {to, _} <- links(graph, node), to not in seen, do: to
    reached(graph, next ++ rest, MapSet.put(seen, node))
  end

  @support %{
    "lib/b.ex" =>
      "defmodule B do\n  def run, do: :ok\n  defp hidden, do: :ok\n  def shown, do: hidden()\nend\n",
    "lib/m.ex" => "defmodule M do\n  defmacro go, do: quote(do: B.run())\nend\n",
    "lib/u.ex" =>
      "defmodule U do\n  defmacro __using__(opts), do: quote(do: @opts(unquote(opts)))\nend\n",
    "lib/s.ex" => "defmodule S do\n  defstruct [:x]\nend\n",
    "lib/e.ex" => "defmodule E do\n  defexception [:message]\nend\n",
    "lib/p.ex" => "defprotocol P do\n  def of(value)\nend\n",
    "lib/impl.ex" => """
    defimpl P, for: S do
      def of(_), do: :s
    end

    defimpl P, for: Integer do
      def of(_), do: :integer
    end
    """,
    "lib/port.ex" => "defmodule Port do\n  def x, do: 1\nend\n",
    "lib/data.txt" => "1\n",
    @test_a => "defmodule ATest do\n  def run, do: :ok\nend\n"
  }

  # `{kind of code, body of the module, node, links besides the one to the module's body}`; `Row` is
  # the module of the row and `:b_run` the function `B.run`.
  @rows [
    {"a call", "def go, do: B.run()", :go, [b_run: :compiler]},
    {"a call of a private function", "def go, do: own()\ndefp own, do: 1", :go, [own: :compiler]},
    {"a capture", "def go, do: &B.run/0", :go, [b_run: :compiler]},
    {"an import", "import B\ndef go, do: run()", :go, [b_run: :compiler]},
    {"a macro and what it expands to", "require M\ndef go, do: M.go()", :go,
     [b_run: :compiler, m_go: :compiler]},
    {"a function the module lacks", "def go, do: apply(B, :gone, [])", :go, [b_all: :compiler]},
    {"a struct", "def go, do: %S{}", :go, [s_body: :compiler]},
    {"a struct in a pattern", "def go(%S{}), do: 1", :go, [s_body: :compiler]},
    {"a rescue", "def go do\nB.run()\nrescue\nE -> 1\nend", :go,
     [b_run: :compiler, e_body: :compiler]},
    {"a module as a value", "def go, do: {B, 1}", :go, [b_all: :compiler]},
    {"an attribute", "@size 1\ndef go, do: @size", :go, [size: :source]},
    {"a file named in a string", ~S|def go, do: File.read!("lib/data.txt")|, :go,
     [data: :source]},
    {"a name nothing in the body can use", "@size B\ndef go, do: 1", :body, []},
    {"the same name when all of the module is reached", "@size B\ndef go, do: 1", :all,
     [b_all: :compiler, docs: :source, go: :compiler]},
    {"a name a `use` in the body can use", "use U, with: B\ndef go, do: 1", :body,
     [b_all: :compiler, docs: :source, go: :source, u_using: :compiler]},
    {"a call the body runs", "B.run()\ndef go, do: 1", :body, [b_run: :compiler]},
    {"a call an attribute's value runs", "@size B.run()\ndef go, do: 1", :size,
     [b_run: :compiler]},
    {"a call of a value nothing reads", "@size B.run()\ndef go, do: 1", :body, []},
    {"a call of a value a driven body can read", "use U\n@size B.run()\ndef go, do: 1", :body,
     [b_run: :compiler, docs: :source, go: :source, size: :source, u_using: :compiler]},
    {"code outside a module", "end\nB.run()\nif true do", :top, [b_run: :compiler]}
  ]

  @nodes %{
    b_run: {"lib/b.ex", {:fun, [:B], :run}},
    b_all: {"lib/b.ex", {:all, [:B]}},
    m_go: {"lib/m.ex", {:fun, [:M], :go}},
    s_body: {"lib/s.ex", {:body, [:S]}},
    e_body: {"lib/e.ex", {:body, [:E]}},
    u_using: {"lib/u.ex", {:fun, [:U], :__using__}},
    data: {"lib/data.txt", :file}
  }

  defp row_node(:top, path, _module), do: {path, :top}
  defp row_node(kind, path, module) when kind in [:all, :body, :docs], do: {path, {kind, module}}
  defp row_node(:size, path, module), do: {path, {:attr, module, :size}}
  defp row_node(name, path, module), do: @nodes[name] || {path, {:fun, module, name}}

  test "each kind of code has the links of its row", %{tmp_dir: root} do
    rows = for {row, n} <- Enum.with_index(@rows), do: {row, "lib/row#{n}.ex", :"Row#{n}"}
    files = for {{_, body, _, _}, path, name} <- rows, into: %{}, do: {path, module(name, body)}
    project!(root, Map.merge(@support, files))
    graph = closure(root).links
    assert graph.unrecorded == MapSet.new()

    for {{kind, _body, node, expected}, path, name} <- rows do
      body = {path, {:body, [name]}}
      from = row_node(node, path, [name])

      expected =
        for {to, source} <- expected, into: %{}, do: {row_node(to, path, [name]), [source]}

      assert {kind, Map.delete(links(graph, from), body)} == {kind, expected}
      if node not in [:body, :size, :top], do: assert(links(graph, from)[body] == [:compiler])
    end
  end

  test "an implementation, a port and a configured module have the links of their kind", %{
    tmp_dir: root
  } do
    settings = String.replace(@project[".gatehouse.exs"], "sources: [", ~S|sources: ["mix.exs", |)
    project!(root, Map.put(@support, ".gatehouse.exs", settings))
    app = :code_links_graph_fixture
    :ok = :application.load({:application, app, env: [worker: B], vsn: ~c"1.0.0"})
    on_exit(fn -> :application.unload(app) end)
    Record.configuration(root, CodeLinks.dir(Store.default(root)), "mix.exs", [])

    graph = closure(root, ports: %{Port => M}).links
    impl = &{"lib/impl.ex", {:all, &1}}

    assert links(graph, {"lib/s.ex", {:body, [:S]}}) == %{impl.([:P, :S]) => [:compiler]}
    assert links(graph, {"lib/p.ex", {:body, [:P]}})[impl.([:P, :Integer])] == [:compiler]

    refute is_map_key(links(graph, {"lib/p.ex", {:body, [:P]}}), impl.([:P, :S])),
           "a test of one type reaches the implementation of each"

    assert links(graph, {"lib/port.ex", {:body, [:Port]}}) ==
             %{{"lib/m.ex", {:all, [:M]}} => [:config]}

    assert links(graph, {:source, @test_a})[{"mix.exs", :top}] == [:config]
    assert links(graph, {"mix.exs", :top}) == %{@nodes.b_all => [:config]}
  end
end
