# protects: testing/FR-1374, testing/FR-1375
defmodule Gatehouse.Tests.AffectedSinceBaseTest do
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinksFixture
  alias Gatehouse.Config
  alias Gatehouse.Fixture
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @a "test/shop/hosting/a_test.exs"
  @b_file "lib/shop/hosting/b.ex"
  @c_file "lib/shop/hosting/c.ex"

  setup do
    root = Fixture.write!("closure_project", "since-base")
    on_exit(fn -> File.rm_rf!(root) end)
    GitFixture.repo!(root, %{".gitignore" => ".store/\n"})
    %{root: root, store: Path.join(root, ".store/shop-test-passes"), main: head(root)}
  end

  # A branch cut from `main` changes a file only test A reaches; `main` then
  # changes a file only the C test reaches.
  defp branch_and_move!(root, base \\ "main") do
    GitFixture.git!(root, ["checkout", "-q", "-b", "lane"])
    GitFixture.put!(root, @b_file, "defmodule Shop.Hosting.B do\n  def go, do: :lane\nend\n")
    GitFixture.commit!(root, "branch")
    on_branch!(root, base, @c_file, "defmodule Shop.Hosting.C do\n  def go, do: :base\nend\n")
  end

  defp on_branch!(root, branch, rel, body) do
    GitFixture.git!(root, ["checkout", "-q", branch])
    GitFixture.put!(root, rel, body)
    GitFixture.commit!(root, "#{branch} moves on")
    GitFixture.git!(root, ["checkout", "-q", "lane"])
  end

  defp run(ctx, args, base \\ :unset, mode \\ :module) do
    graph = Closure.build(ctx.root, mode: mode, ports: Fixture.ports(), store: ctx.store)

    Config.with_scoped(:base_env, base, fn ->
      Affected.select(ctx.root, args, graph: graph, store: ctx.store)
    end)

    lines()
  end

  defp lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | lines()]
    after
      0 -> []
    end
  end

  defp head(root), do: root |> GitFixture.git!(["rev-parse", "HEAD"]) |> String.trim()

  @tag scenario: "testing/FR-1374/S1"
  test "the fork, not the tip, starts the diff", ctx do
    branch_and_move!(ctx.root)

    assert run(ctx, ["--since-base", "--dry-run"]) ==
             ["base: main (fork #{ctx.main})", "1 of 3 test files selected", "  #{@a}"]
  end

  @tag scenario: "testing/FR-1374/S2"
  test "a base that moves on keeps the selection", ctx do
    branch_and_move!(ctx.root)
    before = run(ctx, ["--since-base", "--dry-run"])

    on_branch!(ctx.root, "main", "mix.lock", "%{\"x\" => :moved}\n")

    assert run(ctx, ["--since-base", "--dry-run"]) == before
    assert hd(before) == "base: main (fork #{ctx.main})"
  end

  @tag scenario: "testing/FR-1374/S3"
  test "the explanation names the branch's change", ctx do
    branch_and_move!(ctx.root)
    lines = run(ctx, ["--since-base", "--explain", "--dry-run"])

    assert "  #{@a}  <- #{@b_file}" in lines
    refute Enum.any?(lines, &String.contains?(&1, @c_file))
  end

  @tag scenario: "testing/FR-1374/S4"
  test "function reach compares with the fork", ctx do
    pair = fn f, g -> "defmodule Shop.Pair do\n  def f, do: #{f}\n  def g, do: #{g}\nend\n" end
    GitFixture.put!(ctx.root, "lib/shop/pair.ex", pair.(1, 1))

    for name <- ~w(f g) do
      GitFixture.put!(ctx.root, "test/shop/pair_#{name}_test.exs", """
      defmodule Shop.Pair#{String.upcase(name)}Test do
        use ExUnit.Case
        test "#{name}", do: Shop.Pair.#{name}()
      end
      """)
    end

    fork = ctx.root |> GitFixture.commit!("pair") |> head()
    GitFixture.git!(ctx.root, ["checkout", "-q", "-b", "lane"])
    GitFixture.put!(ctx.root, "lib/shop/pair.ex", pair.(2, 1))
    GitFixture.commit!(ctx.root, "branch changes f")
    on_branch!(ctx.root, "main", "lib/shop/pair.ex", pair.(1, 3))
    CodeLinksFixture.record(ctx.root, ctx.store)

    assert run(ctx, ["--since-base", "--explain", "--dry-run"], :unset, :node) == [
             "base: main (fork #{fork})",
             "1 of 5 test files selected",
             "  test/shop/pair_f_test.exs  <- lib/shop/pair.ex: Shop.Pair.f",
             "    test/shop/pair_f_test.exs -> test/shop/pair_f_test.exs: Shop.PairFTest.test f  compiler",
             "    test/shop/pair_f_test.exs: Shop.PairFTest.test f -> lib/shop/pair.ex: Shop.Pair.f  compiler"
           ]
  end

  @tag scenario: "testing/FR-1374/S5"
  test "the base comes from the base resolution", ctx do
    config = Path.join(ctx.root, ".gatehouse.exs")

    File.write!(
      config,
      String.replace(File.read!(config), "[\n  tests:", "[\n  base: \"main\",\n  tests:")
    )

    GitFixture.commit!(ctx.root, "base main")
    GitFixture.git!(ctx.root, ["checkout", "-q", "-b", "develop"])
    GitFixture.put!(ctx.root, "docs/readme.md", "# develop\n")
    develop = ctx.root |> GitFixture.commit!("develop") |> head()
    branch_and_move!(ctx.root, "develop")
    assert Config.get(:base, nil, ctx.root) == "main"

    assert hd(run(ctx, ["--since-base", "--dry-run"], "develop")) ==
             "base: develop (fork #{develop})"
  end

  @tag scenario: "testing/FR-1375/S1"
  test "a missing base runs the whole suite", ctx do
    graph = Closure.build(ctx.root, ports: Fixture.ports())
    for {_test, key} <- Closure.keys_in(graph, graph.tests), do: Store.record(ctx.store, key)
    {:error, reason} = Gatehouse.Base.fork(ctx.root, "nowhere")

    assert run(ctx, ["--since-base", "--dry-run"], "nowhere") ==
             ["base: nowhere, no fork: #{reason}", "3 of 3 test files selected"] ++
               Enum.map(graph.tests, &"  #{&1}")
  end

  @tag scenario: "testing/FR-1375/S2"
  test "an unrelated history runs the whole suite", ctx do
    GitFixture.git!(ctx.root, ["checkout", "-q", "--orphan", "orphan"])
    GitFixture.git!(ctx.root, ["rm", "-rfq", "."])
    GitFixture.put!(ctx.root, "other.txt", "other\n")
    GitFixture.commit!(ctx.root, "orphan")
    GitFixture.git!(ctx.root, ["checkout", "-q", "main"])
    graph = Closure.build(ctx.root, ports: Fixture.ports())
    {:error, reason} = Gatehouse.Base.fork(ctx.root, "orphan")

    assert run(ctx, ["--since-base", "--explain", "--dry-run"], "orphan") ==
             ["base: orphan, no fork: #{reason}", "3 of 3 test files selected"] ++
               Enum.map(graph.tests, &"  #{&1}  <- no fork")
  end
end
