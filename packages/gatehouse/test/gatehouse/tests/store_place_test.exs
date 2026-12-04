# protects: testing/FR-1533
defmodule Gatehouse.Tests.StorePlaceTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Gatehouse.Fixture
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @a "test/shop/hosting/a_test.exs"

  setup do
    root = Fixture.write!("closure_project", "store-place")

    tmp =
      Path.join(System.tmp_dir!(), "gatehouse-store-place-#{System.unique_integer([:positive])}")

    File.mkdir_p!(tmp)
    on_exit(fn -> Enum.each([root, tmp], &File.rm_rf!/1) end)
    %{root: root, tmp: tmp}
  end

  defp store_setting!(root, store) do
    config = Path.join(root, ".gatehouse.exs")
    line = if store, do: "store: #{inspect(store)},", else: ""
    File.write!(config, String.replace(File.read!(config), ~s(store: "shop-test-passes",), line))
  end

  defp git_dir(root), do: Path.join(root, ".git")

  defp key(root, test) do
    graph = Closure.build(root, ports: Fixture.ports())
    Map.new(Closure.keys_in(graph, [test]))[test]
  end

  defp lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | lines()]
    after
      0 -> []
    end
  end

  defp stores_under(dir), do: Path.wildcard(Path.join(dir, "**/*-passes"), match_dot: true)

  @tag scenario: "testing/FR-1533/S1"
  test "two clones share one store", ctx do
    store = Path.join(ctx.tmp, "shared/shop-test-passes")
    store_setting!(ctx.root, store)
    GitFixture.repo!(ctx.root, %{})
    second = Path.join(ctx.tmp, "second")
    GitFixture.git!(ctx.tmp, ["clone", "-q", ctx.root, second])

    assert Store.default(ctx.root) == store
    Store.record(Store.default(ctx.root), key(ctx.root, @a))

    graph = Closure.build(second, ports: Fixture.ports())
    Affected.select(second, ["--dry-run"], graph: graph)
    selected = for "  " <> test <- lines(), do: test

    refute @a in selected
    assert length(selected) == 2
    assert File.regular?(Path.join(store, key(second, @a)))
    assert stores_under(git_dir(ctx.root)) == []
    assert stores_under(git_dir(second)) == []
  end

  @tag scenario: "testing/FR-1533/S2"
  test "a home-relative store expands per user", ctx do
    store_setting!(ctx.root, "~/passes")
    GitFixture.repo!(ctx.root, %{})

    Config.with_scoped(:env, %{"HOME" => ctx.tmp}, fn ->
      Mix.Tasks.Gatehouse.Durations.run(["--root", ctx.root, "--store"])
    end)

    assert lines() == [Path.join(ctx.tmp, "passes")]
  end

  @tag scenario: "testing/FR-1533/S3"
  test "a relative name stays under the git directory", ctx do
    store_setting!(ctx.root, nil)
    GitFixture.repo!(ctx.root, %{})
    key = key(ctx.root, @a)

    Config.with_scoped(:env, %{"HOME" => ctx.tmp}, fn ->
      Store.record(Store.default(ctx.root), key)
    end)

    assert File.regular?(Path.join([git_dir(ctx.root), "gatehouse-test-passes", key]))
    assert stores_under(ctx.tmp) == []
  end

  test "a store path naming its records keeps them beside it", ctx do
    store = Path.join(ctx.tmp, "shop-test-passes")
    store_setting!(ctx.root, store)
    GitFixture.repo!(ctx.root, %{})

    assert Store.skipped_dir(Store.default(ctx.root)) == Path.join(ctx.tmp, "shop-test-skipped")
    Mix.Tasks.Gatehouse.Durations.run(["--store", "--root", ctx.root])
    assert lines() == [store]
  end
end
