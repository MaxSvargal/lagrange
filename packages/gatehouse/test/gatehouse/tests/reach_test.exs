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
  """
  # protects: testing/FR-1296
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Closure

  @moduletag :tmp_dir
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

  defp closure(root), do: Closure.closure(root, @test, mode: :node, ports: %{})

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

    assert Closure.affected(root, ["lib/fx/a.ex"], mode: :node, ports: %{}) ==
             [{@test, "unparsed: lib/fx/a.ex"}]
  end
end
