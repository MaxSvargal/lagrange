defmodule Gatehouse.OpenSpec.DepsCacheTest do
  # protects: one read-only deps/ per mix.lock and one dependency build per lock and env, shared by every worktree, copied only where a worktree writes (testing/FR-1109)
  # guards: plain ExUnit, the laws hold on real files, links and inodes a fixture cannot stand in for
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

  @tag scenario: "testing/FR-12195/S1"
  test "worktrees of one lock link one cache made once, read-only; another lock gets its own",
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
      assert {:ok, ^cache} = :file.read_link(Path.join(dir, "deps")) |> to_str()
      assert DepsCache.linked?(dir)
      assert inode(Path.join(dir, "deps/jason/lib/jason.ex")) == inode(file)
    end

    assert {:error, :eacces} = File.write(file, "changed")
    assert Path.wildcard(Path.join(tmp, "cache/*.tmp.*")) == []

    other = checkout(tmp, "other", @lock <> "# other\n")
    assert {:ok, other_cache} = DepsCache.link(other)
    assert other_cache != cache
    assert {:ok, %File.Stat{type: :symlink}} = File.lstat(Path.join(other, "deps"))
  end

  @tag scenario: "testing/FR-12195/S2"
  test "a deps/ holding what mix.lock does not lock is not shared", %{tmp_dir: tmp} do
    dir = checkout(tmp, "pathdep")
    put(dir, "deps/hooks/mix.exs", "hooks\n")

    assert DepsCache.link(dir) == :absent
    assert {:ok, %File.Stat{type: :directory}} = File.lstat(Path.join(dir, "deps"))
    assert DepsCache.link(put_lock(Path.join(tmp, "wt"), @lock), :existing) == :absent
  end

  @tag scenario: "testing/FR-12195/S3"
  test "own/1 gives the worktree a writable copy and leaves the cache as it was",
       %{tmp_dir: tmp} do
    seed = checkout(tmp, "seed")
    dir = put_lock(Path.join(tmp, "wt"), @lock)
    {:ok, cache} = DepsCache.link(dir, Path.join(seed, "deps"))

    put(dir, "mix.lock", @lock <> "# moved\n")
    refute DepsCache.linked?(dir)
    assert DepsCache.own(dir) == :ok

    assert {:ok, %File.Stat{type: :directory}} = File.lstat(Path.join(dir, "deps"))
    File.write!(Path.join(dir, "deps/jason/lib/jason.ex"), "mine")
    assert File.read!(Path.join(cache, "jason/lib/jason.ex")) =~ "defmodule Jason"
  end

  @tag scenario: "testing/FR-12195/S4"
  test "gc drops a cache no worktree links to and keeps one that is linked", %{tmp_dir: tmp} do
    seed = checkout(tmp, "seed")
    kept = put_lock(Path.join(tmp, "kept"), @lock)
    gone = put_lock(Path.join(tmp, "gone"), @lock <> "# gone\n")
    {:ok, live} = DepsCache.link(kept, Path.join(seed, "deps"))
    {:ok, dead} = DepsCache.link(gone, Path.join(seed, "deps"))

    File.rm_rf!(gone)

    assert DepsCache.gc() == [dead]
    refute File.exists?(dead)
    assert File.dir?(live)
    assert DepsCache.gc() == []
  end

  @tag scenario: "testing/FR-12195/S5"
  test "clone_in links deps/, hard-links dependency builds and copies the project's apps",
       %{tmp_dir: tmp} do
    root = checkout(tmp, "root")

    for app <- ~w(jason telemetry root_app) do
      put(root, "_build/test/lib/#{app}/ebin/#{app}.beam", "beam #{app}")
      put(root, "_build/test/lib/#{app}/.mix/compile.lock", "")
    end

    dir = put_lock(Path.join(tmp, "lane"), @lock)
    assert LaneNew.clone_in(root, dir) == :ok
    assert DepsCache.linked?(dir)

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

  defp put_lock(dir, lock) do
    put(dir, "mix.lock", lock)
    dir
  end

  defp to_str({:ok, target}), do: {:ok, to_string(target)}
end
