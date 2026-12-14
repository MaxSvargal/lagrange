# protects: testing/FR-2079
defmodule Gatehouse.Tests.SharedPassesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Fixture
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @a "test/shop/hosting/a_test.exs"
  @c "test/shop/hosting/c_test.exs"
  @s "test/shop/engine/store_test.exs"

  setup do
    root = Fixture.write!("closure_project", "shared")
    on_exit(fn -> File.rm_rf!(root) end)
    GitFixture.repo!(root, %{".gitignore" => ".store/\n.shared/\n"})

    %{
      root: root,
      store: Path.join(root, ".store/shop-test-passes"),
      shared: Path.join(root, ".shared/shop-test-passes")
    }
  end

  defp graph(ctx), do: Closure.build(ctx.root, ports: Fixture.ports())
  defp key(ctx, test), do: Map.new(Closure.keys_in(graph(ctx), [test]))[test]

  defp select(ctx, shared) do
    Affected.select(ctx.root, ["--dry-run"], graph: graph(ctx), store: ctx.store, shared: shared)
    lines()
  end

  defp lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | lines()]
    after
      0 -> []
    end
  end

  defp selected(lines), do: for("  " <> test <- lines, do: test) |> Enum.sort()

  @tag scenario: "testing/FR-2079/S1"
  test "a file the shared store passed under its key is not selected", ctx do
    Store.record(ctx.shared, key(ctx, @a))

    lines = select(ctx, ctx.shared)

    assert "shared passes: 1 merged from #{ctx.shared}" in lines
    assert selected(lines) == Enum.sort([@c, @s])
    assert File.ls!(ctx.shared) == [key(ctx, @a)]
  end

  @tag scenario: "testing/FR-2079/S2"
  test "a shared pass under another key selects the file", ctx do
    Store.record(ctx.shared, key(ctx, @a))

    GitFixture.put!(
      ctx.root,
      "lib/shop/hosting/b.ex",
      "defmodule Shop.Hosting.B do\n  def go, do: :moved\nend\n"
    )

    assert @a in selected(select(ctx, ctx.shared))
  end

  @tag scenario: "testing/FR-2079/S3"
  test "an unreachable shared store selects on the local one and says so", ctx do
    Store.record(ctx.store, key(ctx, @a))
    gone = Path.join(ctx.root, "nowhere")

    lines = select(ctx, gone)

    assert [line] = Enum.filter(lines, &String.starts_with?(&1, "shared passes"))
    assert line =~ "shared passes unreachable, selecting on the local store: #{gone}"
    assert selected(lines) == Enum.sort([@c, @s])
  end
end
