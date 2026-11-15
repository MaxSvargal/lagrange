defmodule Gatehouse.Tests.NodeKeyTest do
  @moduledoc """
  `testing/FR-1297/S1` -- a comment or format change keeps the key.
  `testing/FR-1297/S2` -- a change to a reached private function moves the key.
  `testing/FR-1297/S3` -- a change to an unreached function of the same file keeps the key.
  `testing/FR-1297/S4` -- a new function that shadows an import moves the key.
  `testing/FR-1297/S5` -- a removed function moves the key.
  `testing/FR-1297/S6` -- a node that reads its position moves the key when it moves.
  `testing/FR-003/S6` -- a change to an unreached function keeps the recorded pass.
  """
  # protects: testing/FR-1297
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @moduletag :tmp_dir
  @test "test/fx/a_test.exs"
  @a "lib/fx/a.ex"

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
    for {path, body} <- files, do: put!(root, path, body)
    root
  end

  defp put!(root, path, body) do
    full = Path.join(root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, body)
  end

  defp test_calling(call) do
    """
    defmodule Fx.ATest do
      use ExUnit.Case
      test "a", do: #{call}
    end
    """
  end

  defp key(root), do: Closure.key(root, @test, mode: :node, ports: %{})

  # The key before and after `a.ex` becomes `after`.
  defp keys(root, files, after_a) do
    project!(root, files)
    before = key(root)
    put!(root, @a, after_a)
    {before, key(root)}
  end

  @tag scenario: "testing/FR-1297/S1"
  test "a comment or format change", %{tmp_dir: root} do
    {before, now} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: g(1)\n  def g(x), do: x\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        """
        defmodule Fx.A do
          # f calls g.
          def f do
            g(1)
          end

          def g(x),
            do: x
        end
        """
      )

    assert now == before
  end

  @tag scenario: "testing/FR-1297/S2"
  test "a reached function changes", %{tmp_dir: root} do
    {before, now} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: p()\n  defp p, do: :ok\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n  def f, do: p()\n  defp p, do: :changed\nend\n"
      )

    refute now == before
  end

  @tag scenario: "testing/FR-1297/S3"
  test "an unreached function of the same file changes", %{tmp_dir: root} do
    {before, now} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: Fx.B.h()\nend\n",
          "lib/fx/b.ex" => "defmodule Fx.B do\n  def h, do: :ok\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: :changed\nend\n"
      )

    assert now == before
  end

  @tag scenario: "testing/FR-1297/S4"
  test "a new function shadows an import", %{tmp_dir: root} do
    {before, now} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  import Fx.I\n  def f, do: h()\nend\n",
          "lib/fx/i.ex" => "defmodule Fx.I do\n  def h, do: :ok\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n  import Fx.I\n  def f, do: h()\n  def h, do: :own\nend\n"
      )

    refute now == before
  end

  @tag scenario: "testing/FR-1297/S5"
  test "a removed function", %{tmp_dir: root} do
    {before, now} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: :ok\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n  def g, do: :ok\nend\n"
      )

    refute now == before
  end

  @tag scenario: "testing/FR-1297/S6"
  test "a node that reads its position", %{tmp_dir: root} do
    {before, now} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: __ENV__.line\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n\n  def f, do: __ENV__.line\nend\n"
      )

    refute now == before
  end

  test "a node that does not read its position keeps its key when it moves", %{tmp_dir: root} do
    {before, now} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: :ok\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n\n\n  def f, do: :ok\nend\n"
      )

    assert now == before
  end

  test "GATEHOUSE_CLOSURE names the mode, the module closure by default" do
    assert Closure.mode(nil) == :module
    assert Closure.mode("module") == :module
    assert Closure.mode("node") == :node
    assert_raise ArgumentError, ~r/node or module/, fn -> Closure.mode("nodes") end
  end

  @tag scenario: "testing/FR-003/S6"
  test "a change to an unreached function keeps the pass", %{tmp_dir: root} do
    project!(root, %{
      @a => "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: :ok\nend\n",
      @test => test_calling("Fx.A.f()")
    })

    store = Path.join(root, ".store/fx-test-passes")
    :ok = Store.record(store, key(root))
    put!(root, @a, "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: :changed\nend\n")

    refute @test in Closure.unpassed(root, store, mode: :node, ports: %{})

    put!(root, @a, "defmodule Fx.A do\n  def f, do: :changed\n  def g, do: :changed\nend\n")
    assert @test in Closure.unpassed(root, store, mode: :node, ports: %{})
  end
end
