defmodule Gatehouse.Tests.NodeKeyTest do
  @moduledoc """
  `testing/FR-1297/S1` -- a comment or format change keeps the key.
  `testing/FR-1297/S2` -- a change to a reached private function moves the key.
  `testing/FR-1297/S3` -- a change to an unreached function of the same file keeps the key.
  `testing/FR-1297/S4` -- a new function that shadows an import moves the key.
  `testing/FR-1297/S5` -- a removed function moves the key.
  `testing/FR-1297/S6` -- a node that reads its position moves the key when it moves.
  `testing/FR-1297/S7` -- a change to a non-code file the test reads selects it and names the file.
  `testing/FR-003/S6` -- a change to an unreached function keeps the recorded pass.
  """
  # protects: testing/FR-1297
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinksFixture
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Settings
  alias Gatehouse.Tests.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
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

  defp store(root), do: Path.join(root, ".store/fx-test-passes")

  # The node graph over the records of the tree as it is.
  defp graph(root) do
    CodeLinksFixture.record(root, store(root))
    Closure.build(root, mode: :node, ports: %{}, store: store(root))
  end

  defp key(root), do: root |> graph() |> Closure.keys_in([@test]) |> Map.fetch!(@test)
  defp since(root), do: root |> graph() |> Affected.since("HEAD")

  # The key before and after `a.ex` becomes `after_a`, and what the change
  # from the committed base selects.
  defp keys(root, files, after_a) do
    project!(root, files)
    GitFixture.repo!(root, %{})
    before = key(root)
    put!(root, @a, after_a)
    {before, key(root), since(root)}
  end

  @tag scenario: "testing/FR-1297/S1"
  test "a comment or format change", %{tmp_dir: root} do
    {before, now, selected} =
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
    assert selected == []
  end

  @tag scenario: "testing/FR-1297/S2"
  test "a reached function changes", %{tmp_dir: root} do
    {before, now, selected} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: p()\n  defp p, do: :ok\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n  def f, do: p()\n  defp p, do: :changed\nend\n"
      )

    refute now == before
    assert selected == [{@test, "lib/fx/a.ex: Fx.A.p"}]
  end

  @tag scenario: "testing/FR-1297/S3"
  test "an unreached function of the same file changes", %{tmp_dir: root} do
    {before, now, selected} =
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
    assert selected == []
  end

  @tag scenario: "testing/FR-1297/S4"
  test "a new function shadows an import", %{tmp_dir: root} do
    {before, now, selected} =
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
    assert selected == [{@test, "lib/fx/a.ex: Fx.A.h"}]
  end

  @tag scenario: "testing/FR-1297/S5"
  test "a removed function", %{tmp_dir: root} do
    {before, now, selected} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: :ok\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n  def g, do: :ok\nend\n"
      )

    refute now == before
    assert selected == [{@test, "lib/fx/a.ex: Fx.A.f"}]
  end

  @tag scenario: "testing/FR-1297/S6"
  test "a node that reads its position", %{tmp_dir: root} do
    {before, now, selected} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: __ENV__.line\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n\n  def f, do: __ENV__.line\nend\n"
      )

    refute now == before
    assert selected == [{@test, "lib/fx/a.ex: Fx.A.f"}]
  end

  test "a node that does not read its position keeps its key when it moves", %{tmp_dir: root} do
    {before, now, selected} =
      keys(
        root,
        %{
          @a => "defmodule Fx.A do\n  def f, do: :ok\nend\n",
          @test => test_calling("Fx.A.f()")
        },
        "defmodule Fx.A do\n\n\n  def f, do: :ok\nend\n"
      )

    assert now == before
    assert selected == []
  end

  @tag scenario: "testing/FR-1297/S7"
  test "a non-code file the test reads", %{tmp_dir: root} do
    project!(root, %{
      @a => "defmodule Fx.A do\n  def f, do: File.read!(\"priv/rules.txt\")\nend\n",
      "priv/rules.txt" => ~s|["lib/fx/e.ex"]\n|,
      "lib/fx/e.ex" => "defmodule Fx.E do\n  def h, do: :ok\nend\n",
      @test => test_calling("Fx.A.f()")
    })

    GitFixture.repo!(root, %{})
    before = key(root)
    put!(root, "priv/rules.txt", ~s|["lib/fx/e.ex", "lib/fx/b.ex"]\n|)

    refute key(root) == before
    assert since(root) == [{@test, "priv/rules.txt"}]

    assert :none =
             Affected.select(root, ["--since", "HEAD", "--explain", "--dry-run"],
               graph: graph(root),
               store: store(root)
             )

    assert_received {:mix_shell, :info, ["  test/fx/a_test.exs  <- priv/rules.txt"]}
  end

  test "a key over the test tree holds no library function", %{tmp_dir: root} do
    project!(root, %{
      @a => "defmodule Fx.A do\n  def f, do: :ok\nend\n",
      "test/support/help.ex" => "defmodule Fx.Help do\n  def h, do: Fx.A.f()\nend\n",
      ".gatehouse.exs" => String.replace(@settings, ~s("lib/**/*.ex"), ~s("{lib,test}/**/*.ex")),
      @test => test_calling("Fx.Help.h()")
    })

    keys = fn ->
      graph = graph(root)
      tree = Closure.keys_in(graph, [@test], &String.starts_with?(&1, "test/"))
      {Closure.keys_in(graph, [@test])[@test], tree[@test]}
    end

    {full, tree} = keys.()

    put!(root, @a, "defmodule Fx.A do\n  def f, do: :changed\nend\n")
    {full_after, tree_after} = keys.()
    assert full_after != full
    assert tree_after == tree

    put!(root, "test/support/help.ex", "defmodule Fx.Help do\n  def h, do: {Fx.A.f()}\nend\n")
    assert elem(keys.(), 1) != tree
  end

  test "GATEHOUSE_CLOSURE names the mode, the function-level closure by default" do
    settings = Settings.build("/none", [])
    assert Closure.mode(settings, nil) == :node
    assert Closure.mode(settings, "module") == :module
    assert Closure.mode(settings, "node") == :node
    assert_raise ArgumentError, ~r/node or module/, fn -> Closure.mode(settings, "nodes") end
  end

  @tag scenario: "testing/FR-003/S6"
  test "a change to an unreached function keeps the pass", %{tmp_dir: root} do
    project!(root, %{
      @a => "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: :ok\nend\n",
      @test => test_calling("Fx.A.f()")
    })

    :ok = Store.record(store(root), key(root))
    put!(root, @a, "defmodule Fx.A do\n  def f, do: :ok\n  def g, do: :changed\nend\n")

    refute @test in Closure.unpassed_in(graph(root), store(root))

    put!(root, @a, "defmodule Fx.A do\n  def f, do: :changed\n  def g, do: :changed\nend\n")
    assert @test in Closure.unpassed_in(graph(root), store(root))
  end
end
