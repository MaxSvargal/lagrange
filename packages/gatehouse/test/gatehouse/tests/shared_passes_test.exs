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

  @tag scenario: "testing/FR-2079/S4"
  test "a merged pass keeps the time its store recorded it, so it still ages out", ctx do
    Store.record(ctx.shared, "old")
    old = System.os_time(:second) - 40 * 86_400
    File.touch!(Path.join(ctx.shared, "old"), old)

    assert {:ok, 1} = Store.merge_shared(ctx.store, ctx.shared)
    assert %{mtime: ^old} = File.stat!(Path.join(ctx.store, "old"), time: :posix)
    assert Store.prune(ctx.store, 30) == 1
    refute Store.passed?(ctx.store, "old")
  end

  @tag scenario: "testing/FR-2079/S4"
  test "another host's passes come over ssh with their times", ctx do
    bin = Path.join(ctx.root, ".store/bin")
    File.mkdir_p!(bin)
    ssh = Path.join(bin, "ssh")
    File.write!(ssh, "#!/bin/sh\n[ \"$5\" = gate@check ] || exit 9\nexec sh -c \"$6\"\n")
    File.chmod!(ssh, 0o755)
    Gatehouse.Config.put_scoped(:env, %{"PATH" => bin <> ":" <> System.get_env("PATH", "")})

    Store.record(ctx.shared, "far")
    at = System.os_time(:second) - 86_400
    File.touch!(Path.join(ctx.shared, "far"), at)

    assert {:ok, 1} = Store.merge_shared(ctx.store, "gate@check:#{ctx.shared}")
    assert %{mtime: ^at} = File.stat!(Path.join(ctx.store, "far"), time: :posix)

    assert {:unreachable, why} = Store.merge_shared(ctx.store, "gate@gone:#{ctx.shared}")
    assert why =~ "gate@gone:"
  end
end
