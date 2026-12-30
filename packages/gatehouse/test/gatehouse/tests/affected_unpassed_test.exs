# protects: testing/FR-1532
defmodule Gatehouse.Tests.AffectedUnpassedTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Gatehouse.Fixture
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @a "test/shop/hosting/a_test.exs"
  @b "test/shop/hosting/b_test.exs"
  @d "test/shop/hosting/d_test.exs"
  @c "test/shop/hosting/c_test.exs"
  @s "test/shop/engine/store_test.exs"

  setup do
    root = Fixture.write!("closure_project", "unpassed")
    on_exit(fn -> File.rm_rf!(root) end)
    GitFixture.repo!(root, %{".gitignore" => ".store/\n"})
    %{root: root, store: Path.join(root, ".store/shop-test-passes")}
  end

  defp reaching_b(name) do
    mod = String.upcase(name)

    "defmodule Shop.Hosting.#{mod}Test do\n  use ExUnit.Case\n  test \"#{name}\", do: Shop.Hosting.B.go()\nend\n"
  end

  # Tests B and D reach `b.ex` directly, test A through `a.ex`; the lane
  # branch then changes `b.ex`, and its first run passed A, failed B and
  # skipped the whole of D.
  defp first_run!(ctx) do
    GitFixture.put!(ctx.root, @b, reaching_b("b"))
    GitFixture.put!(ctx.root, @d, reaching_b("d"))
    GitFixture.commit!(ctx.root, "b and d tests")
    GitFixture.git!(ctx.root, ["checkout", "-q", "-b", "lane"])

    GitFixture.put!(
      ctx.root,
      "lib/shop/hosting/b.ex",
      "defmodule Shop.Hosting.B do\n  def go, do: :lane\nend\n"
    )

    GitFixture.commit!(ctx.root, "branch")

    keys = Map.new(Closure.keys_in(graph(ctx), [@a, @d]))
    Store.record(ctx.store, keys[@a])
    Store.record_skip(ctx.store, keys[@d])
  end

  defp graph(ctx), do: Closure.build(ctx.root, ports: Fixture.ports())

  defp run(ctx, args, base \\ :unset) do
    Config.with_scoped(:base_env, base, fn ->
      Affected.select(ctx.root, args, graph: graph(ctx), store: ctx.store)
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

  defp selected(lines),
    do: for("  " <> rest <- lines, not String.contains?(rest, ": recorded "), do: rest)

  @tag scenario: "testing/FR-1532/S1"
  test "a rerun on the same tree selects only the failed file", ctx do
    first_run!(ctx)

    assert [_base | rest] = run(ctx, ["--since-base", "--dry-run"])
    assert hd(rest) == "3 of 5 test files selected"

    assert [_base | rest] = run(ctx, ["--since-base", "--unpassed", "--dry-run"])

    assert rest == [
             "1 of 5 test files selected (1 with a recorded pass, 1 with a recorded skip)",
             "  #{@b}"
           ]
  end

  @tag scenario: "testing/FR-1532/S2"
  test "no fork still subtracts the passes", ctx do
    graph = graph(ctx)
    Store.record(ctx.store, Map.new(Closure.keys_in(graph, [@a]))[@a])
    {:error, reason} = Gatehouse.Base.fork(ctx.root, "nowhere")

    assert run(ctx, ["--since-base", "--unpassed", "--dry-run"], "nowhere") == [
             "base: nowhere, no fork: #{reason}",
             "2 of 3 test files selected (1 with a recorded pass)",
             "  #{@s}",
             "  #{@c}"
           ]
  end

  @tag scenario: "testing/FR-1532/S3"
  test "explain names the dropped files and the flag alone changes nothing", ctx do
    first_run!(ctx)

    lines = run(ctx, ["--since-base", "--unpassed", "--explain", "--dry-run"])
    assert "  #{@a}: recorded pass" in lines
    assert "  #{@d}: recorded skip" in lines
    assert "  #{@b}  <- lib/shop/hosting/b.ex: Shop.Hosting.B.go" in lines

    alone = run(ctx, ["--unpassed", "--dry-run"])
    assert alone == run(ctx, ["--dry-run"])
    assert Enum.sort(selected(alone)) == Enum.sort([@b, @c, @s])
  end

  test "without the flag a diff selection keeps its passes", ctx do
    first_run!(ctx)
    assert [_base, "3 of 5 test files selected" | rest] = run(ctx, ["--since-base", "--dry-run"])
    assert Enum.sort(rest) == Enum.sort(["  #{@a}", "  #{@b}", "  #{@d}"])
    assert [_count | rest] = run(ctx, ["--since", "main", "--unpassed", "--dry-run"])
    assert rest == ["  #{@b}"]
  end
end
