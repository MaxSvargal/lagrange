defmodule Gatehouse.Tests.ReachTest do
  @moduledoc """
  `testing/FR-1296/S1` -- a function of a reached module the test cannot run stays out.
  `testing/FR-1296/S2` -- a private function below a public one is reached.
  `testing/FR-1296/S3` -- an attribute a reached function reads is reached, an unread one is not.
  `testing/FR-1296/S4` -- a module passed as a value reaches all of it.
  `testing/FR-1296/S5` -- a function the module does not define reaches all of it.
  `testing/FR-1296/S6` -- a module whose compile is driven reaches all of itself.
  `testing/FR-1296/S7` -- a behaviour declared in a nested module is reached.
  `testing/FR-1296/S8` -- an imported function is reached.
  `testing/FR-1296/S9` -- a file read as data is a leaf.
  `testing/FR-1296/S10` -- a file the code evaluates is followed as code.
  `testing/FR-1296/S11` -- a file the parser cannot read is selected, named `unparsed:`.
  `testing/FR-1296/S12` -- the own reach leaves out the helper and the globals.
  `testing/FR-1296/S13` -- a dependency only for development and tests selects no test that reaches none of it.
  `testing/FR-1296/S14` -- a `use` the settings name as inert does not drive its module.
  `testing/FR-1296/S15` -- a Mix task run by its name reaches all of the task's module.
  A module defined in two files keeps its nodes per file.
  """
  # protects: testing/FR-1296
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinksFixture
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.ReachReport

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @test "test/fx/a_test.exs"

  @settings """
  [
    tests: [
      sources: ["lib/**/*.ex"],
      tests: ["test/**/*_test.exs"],
      globals: ["mix.lock"],
      store: "fx-test-passes"
    ]
  ]
  """

  defp project!(root, files) do
    files = Map.merge(%{".gatehouse.exs" => @settings, "mix.lock" => "%{}\n"}, files)

    for {path, body} <- files do
      full = Path.join(root, path)
      File.mkdir_p!(Path.dirname(full))
      File.write!(full, body)
    end

    root
  end

  defp test_calling(call) do
    """
    defmodule Fx.ATest do
      use ExUnit.Case
      test "a", do: #{call}
    end
    """
  end

  defp leaf(name), do: "defmodule Fx.#{name} do\n  def h, do: :ok\n  def k, do: :ok\nend\n"

  # The node graph over the records of the tree.
  defp nodes(root, opts \\ [ports: %{}]) do
    store = Path.join(root, ".store/fx-test-passes")
    CodeLinksFixture.record(root, store)
    Closure.build(root, [mode: :node, store: store] ++ opts)
  end

  defp closure(root), do: root |> nodes() |> Closure.closure_in(@test)

  @tag scenario: "testing/FR-1296/S1"
  test "a function of a reached module that the test cannot run", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def f, do: :ok
        def g, do: Fx.B.h()
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.f()")
    })

    closure = closure(root)
    assert "lib/fx/a.ex" in closure
    refute "lib/fx/b.ex" in closure
  end

  @tag scenario: "testing/FR-1296/S2"
  test "a private function below a public one", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def f, do: p()
        defp p, do: Fx.B.h()
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.f()")
    })

    assert "lib/fx/b.ex" in closure(root)
  end

  @tag scenario: "testing/FR-1296/S3"
  test "an attribute a reached function reads", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        @x Fx.C.k()
        @y Fx.D.k()
        def f, do: @x
      end
      """,
      "lib/fx/c.ex" => leaf("C"),
      "lib/fx/d.ex" => leaf("D"),
      @test => test_calling("Fx.A.f()")
    })

    closure = closure(root)
    assert "lib/fx/c.ex" in closure
    refute "lib/fx/d.ex" in closure
  end

  @tag scenario: "testing/FR-1296/S4"
  test "a module passed as a value", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def f, do: :ok
        def g, do: Fx.B.h()
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("(name = :g; apply(Fx.A, name, []))")
    })

    assert "lib/fx/b.ex" in closure(root)
  end

  @tag scenario: "testing/FR-1296/S5"
  test "a function the module does not define", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def g, do: Fx.B.h()
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.gen()")
    })

    assert "lib/fx/b.ex" in closure(root)
  end

  @tag scenario: "testing/FR-1296/S6"
  test "a module whose compile is driven", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        use Fx.D
        def f, do: :ok
        defp p, do: Fx.B.h()
      end
      """,
      "lib/fx/d.ex" => """
      defmodule Fx.D do
        defmacro __using__(_opts), do: quote(do: :ok)
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.f()")
    })

    closure = closure(root)
    assert "lib/fx/b.ex" in closure
    assert "lib/fx/d.ex" in closure
  end

  @tag scenario: "testing/FR-1296/S14"
  test "a use the settings name as inert", %{tmp_dir: root} do
    project!(root, %{
      ".gatehouse.exs" =>
        String.replace(@settings, "globals:", ~s|inert_uses: ["Fx.D"],\n    globals:|),
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        use Fx.D
        def f, do: :ok
        defp p, do: Fx.B.h()
      end
      """,
      "lib/fx/d.ex" => """
      defmodule Fx.D do
        defmacro __using__(_opts), do: quote(do: :ok)
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.f()")
    })

    closure = closure(root)
    assert "lib/fx/d.ex" in closure
    refute "lib/fx/b.ex" in closure
  end

  @tag scenario: "testing/FR-1296/S15"
  test "a Mix task run by its name", %{tmp_dir: root} do
    task = fn name, call ->
      "defmodule Mix.Tasks.#{name} do\n  use Mix.Task\n  def run(_args), do: #{call}\nend\n"
    end

    project!(root, %{
      "lib/mix/tasks/fx.up.ex" => task.("Fx.Up", "Fx.B.h()"),
      "lib/mix/tasks/fx_kit.down.ex" => task.("FxKit.Down", "Fx.C.k()"),
      "lib/mix/tasks/fx.other.ex" => task.("Fx.Other", "Fx.D.k()"),
      "lib/fx/b.ex" => leaf("B"),
      "lib/fx/c.ex" => leaf("C"),
      "lib/fx/d.ex" => leaf("D"),
      @test => test_calling(~s|(Mix.Task.run("fx.up", []); System.cmd("mix", ["fx_kit.down"]))|)
    })

    closure = closure(root)
    assert "lib/mix/tasks/fx.up.ex" in closure
    assert "lib/fx/b.ex" in closure
    assert "lib/mix/tasks/fx_kit.down.ex" in closure
    assert "lib/fx/c.ex" in closure
    refute "lib/mix/tasks/fx.other.ex" in closure
    refute "lib/fx/d.ex" in closure
  end

  test "a Mix task's name in a pattern runs nothing", %{tmp_dir: root} do
    task = fn name, call ->
      "defmodule Mix.Tasks.Fx.#{name} do\n  use Mix.Task\n  def run(_args), do: #{call}\nend\n"
    end

    project!(root, %{
      "lib/mix/tasks/fx.up.ex" => task.("Up", "Fx.B.h()"),
      "lib/mix/tasks/fx.down.ex" => task.("Down", "Fx.C.h()"),
      "lib/mix/tasks/fx.sync.ex" => task.("Sync", "Fx.D.h()"),
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def kind(["mix", "fx.up" | _]), do: :up
        def kind(words), do: case(words, do: (["fx.up" = _name] -> :up; _ -> :other))

        def run(name \\\\ "fx.down"), do: Mix.Task.run(name)

        def sync(words) do
          cond do
            Mix.Task.run("fx.sync") -> words
          end
        end
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      "lib/fx/c.ex" => leaf("C"),
      "lib/fx/d.ex" => leaf("D"),
      @test => test_calling("(Fx.A.kind([]); Fx.A.run(); Fx.A.sync([]))")
    })

    closure = closure(root)
    refute "lib/mix/tasks/fx.up.ex" in closure
    refute "lib/fx/b.ex" in closure
    assert "lib/fx/c.ex" in closure
    assert "lib/fx/d.ex" in closure
  end

  @tag scenario: "testing/FR-1296/S13"
  test "a dependency only for development and tests", %{tmp_dir: root} do
    project!(root, %{
      ".gatehouse.exs" => """
      [
        tests: [
          sources: ["packages/*/lib/**/*.ex"],
          tests: ["packages/*/test/**/*_test.exs"],
          globals: ["mix.lock"],
          app_depth: 2,
          store: "fx-test-passes"
        ]
      ]
      """,
      "packages/p/mix.exs" => """
      defmodule P.MixProject do
        use Mix.Project
        def project, do: [app: :p, deps: deps()]
        defp deps, do: [{:g, path: "../g", only: [:dev, :test], runtime: false}]
      end
      """,
      "packages/g/mix.exs" => """
      defmodule G.MixProject do
        use Mix.Project
        def project, do: [app: :g]
      end
      """,
      "packages/p/lib/p.ex" => "defmodule P do\n  def f, do: :ok\nend\n",
      "packages/g/lib/g.ex" => "defmodule G do\n  def h, do: :ok\nend\n",
      "packages/p/test/p_test.exs" => """
      defmodule PTest do
        use ExUnit.Case
        test "f", do: P.f()
      end
      """,
      "packages/g/test/g_test.exs" => """
      defmodule GTest do
        use ExUnit.Case
        test "h", do: G.h()
      end
      """
    })

    selected = root |> nodes() |> Closure.affected_in(["packages/g/lib/g.ex"])
    assert Enum.map(selected, &elem(&1, 0)) == ["packages/g/test/g_test.exs"]
  end

  @tag scenario: "testing/FR-1296/S7"
  test "a behaviour declared in a nested module", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/g.ex" => """
      defmodule Fx.G do
        @callback run() :: :ok
      end
      """,
      @test => """
      defmodule Fx.ATest do
        use ExUnit.Case

        defmodule Runner do
          @behaviour Fx.G
          def run, do: :ok
        end

        test "a", do: :ok
      end
      """
    })

    assert "lib/fx/g.ex" in closure(root)
  end

  @tag scenario: "testing/FR-1296/S8"
  test "an imported function", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        import Fx.I
        def f, do: h()
      end
      """,
      "lib/fx/i.ex" => "defmodule Fx.I do\n  def h, do: :ok\nend\n",
      @test => test_calling("Fx.A.f()")
    })

    assert "lib/fx/i.ex" in closure(root)
  end

  @tag scenario: "testing/FR-1296/S9"
  test "a file read as data is a leaf", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def f, do: File.read!("priv/rules.txt")
      end
      """,
      "priv/rules.txt" => ~s|["lib/fx/e.ex"]\n|,
      "lib/fx/e.ex" => """
      defmodule Fx.E do
        def h, do: "lib/fx/b.ex"
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.f()")
    })

    closure = closure(root)
    assert "priv/rules.txt" in closure
    refute "lib/fx/e.ex" in closure
  end

  @tag scenario: "testing/FR-1296/S10"
  test "a file the code evaluates", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def f, do: Code.require_file("support/x.exs")
      end
      """,
      "support/x.exs" => """
      defmodule Fx.X do
        def run, do: Fx.B.h()
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.f()")
    })

    closure = closure(root)
    assert "support/x.exs" in closure
    assert "lib/fx/b.ex" in closure
  end

  test "the comparison counts apart the pairs through a file evaluated as code",
       %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def f, do: Code.require_file("support/x.exs")
      end
      """,
      "support/x.exs" => """
      defmodule Fx.X do
        def run, do: Fx.B.h()
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.f()")
    })

    nodes = nodes(root)
    modules = Closure.build(root, mode: :module, ports: %{})

    assert ReachReport.compare(nodes, modules) ==
             %{pairs: [], through: 1, files: [{"support/x.exs", 1}]}
  end

  test "an evaluated file whose calls run nothing it names is data", %{tmp_dir: root} do
    seat = ~s|if(match?({:unix, _}, :os.type()), do: "mac")|

    closures =
      for {name, body} <- [
            data:
              ~s|[gates: Fx.C, rule: ~r"lib/x.ex", home: System.get_env("HOME"), seat: #{seat}]|,
            project: "[gates: Fx.C.k()]",
            handed: "[gates: Enum.map([Fx.C], & &1.k())]",
            applied: "[gates: apply(Fx.C, :k, [])]",
            bound: "gates = Fx.C\n[gates: gates.k()]"
          ],
          into: %{} do
        root = Path.join(root, Atom.to_string(name))

        project!(root, %{
          "lib/fx/a.ex" =>
            ~s|defmodule Fx.A do\n  def f, do: Code.eval_file("support/s.exs")\nend\n|,
          "support/s.exs" => body <> "\n",
          "lib/fx/c.ex" => leaf("C"),
          @test => test_calling("Fx.A.f()")
        })

        {name, closure(root)}
      end

    assert Enum.all?(closures, fn {_name, closure} -> "support/s.exs" in closure end)
    assert for({name, closure} <- closures, "lib/fx/c.ex" not in closure, do: name) == [:data]
  end

  test "an evaluated file that defines no module and makes no call is data", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def f, do: Code.eval_file("support/settings.exs")
        def g, do: Code.eval_file("support/boot.exs")
      end
      """,
      "support/settings.exs" => ~s|[sources: ["lib/fx/e.ex"], gates: Fx.C, rule: ~r/x/]\n|,
      "support/boot.exs" => "Fx.E.h()\n",
      "lib/fx/e.ex" => """
      defmodule Fx.E do
        def h, do: Fx.B.h()
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      "lib/fx/c.ex" => leaf("C"),
      @test => test_calling("Fx.A.f()"),
      "test/fx/g_test.exs" => String.replace(test_calling("Fx.A.g()"), "ATest", "GTest")
    })

    data = closure(root)
    assert "support/settings.exs" in data
    refute "lib/fx/e.ex" in data
    refute "lib/fx/c.ex" in data

    code = root |> nodes() |> Closure.closure_in("test/fx/g_test.exs")
    assert "support/boot.exs" in code
    assert "lib/fx/b.ex" in code
  end

  test "the app's mix.exs is a leaf of the closure", %{tmp_dir: root} do
    project!(root, %{
      "mix.exs" => """
      defmodule Fx.MixProject do
        use Mix.Project
        def project, do: [app: :fx, docs: [main: Fx.B]]
      end
      """,
      "lib/fx/a.ex" => leaf("A"),
      "lib/fx/b.ex" => leaf("B"),
      "lib/fx/c.ex" => ~s|defmodule Fx.C do\n  def load, do: Code.eval_file("mix.exs")\nend\n|,
      @test => test_calling("Fx.A.h()")
    })

    closure = closure(root)
    assert "mix.exs" in closure
    assert "lib/fx/a.ex" in closure
    refute "lib/fx/b.ex" in closure
  end

  test "a mix.exs a test names is a leaf", %{tmp_dir: root} do
    project!(root, %{
      "mix.exs" => """
      defmodule Fx.MixProject do
        use Mix.Project
        def project, do: [app: :fx, aliases: [gate: fn _ -> Fx.B.h() end]]
      end
      """,
      "lib/fx/a.ex" => ~s|defmodule Fx.A do\n  def f, do: Code.eval_file("mix.exs")\nend\n|,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.f()")
    })

    graph = nodes(root, [])
    assert "mix.exs" in Closure.closure_in(graph, @test)
    refute "lib/fx/b.ex" in Closure.closure_in(graph, @test)
    assert [{@test, _}] = Closure.affected_in(graph, ["mix.exs"])
    assert [] == Closure.affected_in(graph, ["lib/fx/b.ex"])
  end

  @tag scenario: "testing/FR-1296/S11"
  test "a file the parser cannot read", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => """
      defmodule Fx.A do
        def f, do: (:ok
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      @test => test_calling("Fx.A.f()"),
      "test/fx/b_test.exs" => """
      defmodule Fx.BTest do
        use ExUnit.Case
        test "b", do: Fx.B.h()
      end
      """
    })

    assert root |> nodes() |> Closure.affected_in(["lib/fx/a.ex"]) ==
             [{@test, "unparsed: lib/fx/a.ex"}]
  end

  test "a module defined in two files keeps its nodes per file", %{tmp_dir: root} do
    project!(root, %{
      "support/one.exs" => """
      defmodule Fx.Task do
        def run, do: step()
        defp step, do: Fx.B.h()
      end
      """,
      "support/two.exs" => """
      defmodule Fx.Task do
        def run, do: :ok
        defp step, do: Fx.C.k()
      end
      """,
      "lib/fx/b.ex" => leaf("B"),
      "lib/fx/c.ex" => leaf("C"),
      @test => test_calling(~s|Code.require_file("support/one.exs")|),
      "test/fx/two_test.exs" =>
        String.replace(test_calling(~s|Code.require_file("support/two.exs")|), "ATest", "TwoTest")
    })

    closure = closure(root)
    assert "lib/fx/b.ex" in closure
    refute "support/two.exs" in closure
    refute "lib/fx/c.ex" in closure
  end

  @tag scenario: "testing/FR-1296/S12"
  test "the own reach leaves out the helper and the globals", %{tmp_dir: root} do
    project!(root, %{
      "lib/fx/a.ex" => leaf("A"),
      "lib/fx/k.ex" => "defmodule Fx.K do\n  def boot, do: :ok\nend\n",
      "test/test_helper.exs" => "Fx.K.boot()\nExUnit.start()\n",
      @test => test_calling("Fx.A.h()")
    })

    graph = nodes(root)

    assert ReachReport.stats(graph) == [
             "own reach: p10 2, p50 2, p90 2, max 2 files over 1 test files",
             "full closure: p10 5, p50 5, p90 5, max 5 files over 1 test files",
             "full closure without the globals: p10 4, p50 4, p90 4, max 4 files over 1 test files"
           ]
  end
end
