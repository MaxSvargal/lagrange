defmodule Gatehouse.OpenSpec.DepsCacheTest do
  # protects: one read-only deps/ per mix.lock, copied writable into each worktree, and one dependency build per lock and env (testing/FR-1109)
  # guards: plain ExUnit, the laws hold on real files, modes, inodes and a real Mix compile a fixture cannot stand in for
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{DepsCache, LaneNew}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @lock ~s|%{\n  "jason": {:hex, :jason, "1.4.4"},\n  "telemetry": {:hex, :telemetry, "1.3.0"},\n}\n|

  setup %{tmp_dir: tmp} do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_DEPS_CACHE" => Path.join(tmp, "cache")})
    :ok
  end

  defp checkout(tmp, name, lock \\ @lock) do
    dir = Path.join(tmp, name)
    put(dir, "mix.lock", lock)
    put(dir, "deps/jason/lib/jason.ex", "defmodule Jason do\nend\n")
    put(dir, "deps/telemetry/mix.exs", "telemetry\n")
    dir
  end

  defp inode(path), do: File.stat!(path).inode

  defp writable?(path), do: Bitwise.band(File.stat!(path).mode, 0o220) == 0o220

  @tag scenario: "testing/FR-12195/S1"
  test "worktrees of one lock copy one cache made once, read-only; another lock gets its own",
       %{tmp_dir: tmp} do
    seed = checkout(tmp, "seed")
    worktrees = for n <- 1..6, do: put_lock(Path.join(tmp, "wt#{n}"), @lock)

    caches =
      worktrees
      |> Task.async_stream(&DepsCache.link(&1, Path.join(seed, "deps")), max_concurrency: 6)
      |> Enum.map(fn {:ok, {:ok, cache}} -> cache end)

    assert [cache] = Enum.uniq(caches)
    assert Path.basename(cache) == DepsCache.key(seed)
    file = Path.join(cache, "jason/lib/jason.ex")

    for dir <- worktrees do
      assert {:ok, %File.Stat{type: :directory}} = File.lstat(Path.join(dir, "deps"))
      assert DepsCache.cached?(dir)
      own = Path.join(dir, "deps/jason/lib/jason.ex")
      assert writable?(own) and writable?(Path.join(dir, "deps/jason/lib"))
      refute inode(own) == inode(file)
    end

    assert {:error, :eacces} = File.write(file, "changed")
    refute File.exists?(Path.join(cache, ".gatehouse_deps_cache"))
    assert Path.wildcard(Path.join(tmp, "cache/*.tmp.*")) == []

    other = checkout(tmp, "other", @lock <> "# other\n")
    assert {:ok, other_cache} = DepsCache.link(other)
    assert other_cache != cache
    assert DepsCache.cached?(other)
  end

  @tag scenario: "testing/FR-12195/S2"
  test "a deps/ holding what mix.lock does not lock is not shared", %{tmp_dir: tmp} do
    dir = checkout(tmp, "pathdep")
    put(dir, "deps/hooks/mix.exs", "hooks\n")

    assert DepsCache.link(dir) == :absent
    refute DepsCache.cached?(dir)
    assert DepsCache.link(put_lock(Path.join(tmp, "wt"), @lock), :existing) == :absent
  end

  @tag scenario: "testing/FR-12195/S3"
  test "own/1 turns a deps/ link into a writable copy and leaves its target as it was",
       %{tmp_dir: tmp} do
    seed = checkout(tmp, "seed")

    {:ok, cache} =
      DepsCache.link(put_lock(Path.join(tmp, "first"), @lock), Path.join(seed, "deps"))

    dir = put_lock(Path.join(tmp, "wt"), @lock)
    File.ln_s!(cache, Path.join(dir, "deps"))

    refute DepsCache.cached?(dir)
    assert DepsCache.own(dir) == :ok

    assert {:ok, %File.Stat{type: :directory}} = File.lstat(Path.join(dir, "deps"))
    File.write!(Path.join(dir, "deps/jason/lib/jason.ex"), "mine")
    assert File.read!(Path.join(cache, "jason/lib/jason.ex")) =~ "defmodule Jason"
  end

  @tag scenario: "testing/FR-12195/S4"
  test "gc drops a cache no worktree holds and keeps one that is held", %{tmp_dir: tmp} do
    seed = checkout(tmp, "seed")
    kept = put_lock(Path.join(tmp, "kept"), @lock)
    gone = put_lock(Path.join(tmp, "gone"), @lock <> "# gone\n")
    {:ok, live} = DepsCache.link(kept, Path.join(seed, "deps"))
    {:ok, dead} = DepsCache.link(gone, Path.join(seed, "deps"))

    File.rm_rf!(gone)

    assert DepsCache.gc(kept) == [dead]
    refute File.exists?(dead)
    assert File.dir?(live)
    assert DepsCache.gc(kept) == []
  end

  @tag scenario: "testing/FR-12195/S5"
  test "clone_in copies deps/, hard-links dependency builds and copies the project's apps",
       %{tmp_dir: tmp} do
    root = checkout(tmp, "root")

    for app <- ~w(jason telemetry root_app) do
      put(root, "_build/test/lib/#{app}/ebin/#{app}.beam", "beam #{app}")
      put(root, "_build/test/lib/#{app}/.mix/compile.lock", "")
    end

    dir = put_lock(Path.join(tmp, "lane"), @lock)
    assert LaneNew.clone_in(root, dir) == :ok
    assert DepsCache.cached?(dir)

    [build] = Path.join(tmp, "cache/build/*") |> Path.wildcard() |> Enum.reject(&(&1 =~ ".lock"))
    assert File.ls!(build) |> Enum.sort() == ~w(jason telemetry)

    for app <- ~w(jason telemetry) do
      beam = "lib/#{app}/ebin/#{app}.beam"

      assert inode(Path.join(dir, "_build/test/" <> beam)) ==
               inode(Path.join(build, "#{app}/ebin/#{app}.beam"))

      refute inode(Path.join(dir, "_build/test/lib/#{app}/.mix/compile.lock")) ==
               inode(Path.join(build, "#{app}/.mix/compile.lock"))
    end

    own = Path.join(dir, "_build/test/lib/root_app/ebin/root_app.beam")
    assert File.read!(own) == "beam root_app"
    assert File.stat!(own).links == 1
  end

  @product ~S"""
  defmodule Product.MixProject do
    use Mix.Project

    def project do
      [app: :product, version: "0.1.0", deps: [
        {:lagrange_resource, path: "deps/lagrange/packages/lagrange_resource"},
        {:lagrange_test_kit, path: "deps/lagrange/packages/lagrange_test_kit"}
      ]]
    end
  end
  """

  defp package(name, deps) do
    """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project
      def project, do: [app: :#{name}, version: "0.1.0", deps: #{deps}]
    end
    """
  end

  @tag scenario: "testing/FR-12195/S6"
  test "a slot under _loop gets a group-shared cache and a deps/ of its own its path deps compile in",
       %{tmp_dir: tmp} do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_DEPS_CACHE" => nil})
    lock = ~s|%{\n  "lagrange": {:git, "https://example.invalid/lagrange.git", "abc", []},\n}\n|
    loop = Path.join(tmp, "loops/_loop")
    seed = Path.join(loop, "warm/seed")
    put(seed, "mix.lock", lock)

    put(
      seed,
      "deps/lagrange/packages/lagrange_resource/mix.exs",
      package(
        "lagrange_resource",
        ~s|[{:lagrange_test_kit, path: "../../packages/lagrange_test_kit"}]|
      )
    )

    put(
      seed,
      "deps/lagrange/packages/lagrange_test_kit/mix.exs",
      package("lagrange_test_kit", "[]")
    )

    slot = put_lock(Path.join(loop, "slots/product-1/1"), lock)
    put(slot, "mix.exs", @product)

    assert {:ok, cache} = DepsCache.link(slot, Path.join(seed, "deps"))
    assert Path.dirname(cache) == Path.join(loop, "deps-cache")
    assert Bitwise.band(File.stat!(Path.dirname(cache)).mode, 0o2070) == 0o2070
    assert Bitwise.band(File.stat!(Path.join(cache, "lagrange/packages")).mode, 0o005) == 0o005

    resource = Path.join(slot, "deps/lagrange/packages/lagrange_resource")
    assert {:ok, %File.Stat{type: :directory}} = File.lstat(Path.join(slot, "deps"))
    assert writable?(Path.join(resource, "mix.exs")) and writable?(resource)

    assert {out, 0} =
             System.cmd("mix", ["compile"],
               cd: slot,
               stderr_to_stdout: true,
               env:
                 Gatehouse.Tests.ChildEnv.env([
                   {"MIX_ENV", "test"},
                   {"MIX_DEPS_PATH", nil},
                   {"MIX_BUILD_PATH", nil},
                   {"MIX_BUILD_ROOT", nil},
                   {"MIX_EXS", nil},
                   {"MIX_LOCKFILE", nil}
                 ])
             )

    refute out =~ "differs from"
  end

  defp put_lock(dir, lock) do
    put(dir, "mix.lock", lock)
    dir
  end
end
