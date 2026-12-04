# protects: a relative pass store lives under GATEHOUSE_PASS_STORE when it is set, so two clones of one repository share it and two repositories keep theirs apart (deployment/FR-410/S1, S2)
defmodule Gatehouse.Tests.StoreRootTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Settings
  alias Gatehouse.Tests.Store

  setup do
    tmp =
      Path.join(System.tmp_dir!(), "gatehouse-store-root-#{System.unique_integer([:positive])}")

    File.mkdir_p!(tmp)
    on_exit(fn -> File.rm_rf!(tmp) end)
    %{tmp: tmp}
  end

  defp settings(store), do: %Settings{store: store}

  defp clones(tmp, name) do
    origin = Path.join(tmp, "#{name}-origin")
    File.mkdir_p!(origin)
    GitFixture.repo!(origin, %{"README.md" => name})

    for seat <- ["#{name}-1", "#{name}-2"] do
      path = Path.join(tmp, seat)
      GitFixture.git!(tmp, ["clone", "-q", origin, path])
      path
    end
  end

  defp with_store(dir, fun), do: Config.with_scoped(:env, %{"GATEHOUSE_PASS_STORE" => dir}, fun)

  @tag scenario: "deployment/FR-410/S1"
  test "a pass recorded through one seat clone is seen through the other", %{tmp: tmp} do
    [seat1, seat2] = clones(tmp, "demo")
    shared = Path.join(tmp, "srv/demo.passes")

    with_store(shared, fn ->
      store1 = Store.default(seat1, settings("demo-test-passes"))
      store2 = Store.default(seat2, settings("demo-test-passes"))

      assert store1 == Path.join(shared, "demo-test-passes")
      assert store2 == store1

      Store.record(store1, "k1")
      assert Store.passed?(store2, "k1")
      assert Store.beside(store2, "steps") == Path.join(shared, "demo-test-steps")
    end)
  end

  @tag scenario: "deployment/FR-410/S1"
  test "the store directory need not exist before the first pass", %{tmp: tmp} do
    [seat1, _seat2] = clones(tmp, "demo")
    shared = Path.join(tmp, "not-yet/demo.passes")

    with_store(shared, fn ->
      store = Store.default(seat1, settings("demo-test-passes"))
      assert store == Path.join(shared, "demo-test-passes")
      refute File.exists?(shared)
    end)
  end

  @tag scenario: "deployment/FR-410/S2"
  test "two repositories keep their passes apart", %{tmp: tmp} do
    [a, _] = clones(tmp, "a")
    [b, _] = clones(tmp, "b")

    store_a =
      with_store(Path.join(tmp, "srv/a.passes"), fn ->
        Store.default(a, settings("same-test-passes"))
      end)

    store_b =
      with_store(Path.join(tmp, "srv/b.passes"), fn ->
        Store.default(b, settings("same-test-passes"))
      end)

    Store.record(store_a, "k1")
    refute store_a == store_b
    refute Store.passed?(store_b, "k1")
  end

  test "unset, a relative store stays under the clone's git directory", %{tmp: tmp} do
    [seat1, seat2] = clones(tmp, "demo")

    Config.with_scoped(:env, %{"GATEHOUSE_PASS_STORE" => nil}, fn ->
      store1 = Store.default(seat1, settings("demo-test-passes"))
      assert store1 == Path.join([seat1, ".git", "demo-test-passes"])
      refute store1 == Store.default(seat2, settings("demo-test-passes"))
    end)
  end

  test "an absolute store setting is used as given", %{tmp: tmp} do
    [seat1, _] = clones(tmp, "demo")
    given = Path.join(tmp, "given/demo-test-passes")

    with_store(Path.join(tmp, "srv/demo.passes"), fn ->
      assert Store.default(seat1, settings(given)) == given
    end)
  end
end
