# protects: coding-loop/FR-450 a read-only gate command that finds its checkout's build lock held runs on a private build path copied from `_build/` and removed after, and a writing command keeps the single build and waits on its lock
defmodule Lagrange.Loop.PrivateBuildTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.PrivateBuild

  setup %{tmp_dir: dir} do
    build = Path.join(dir, "_build/test")
    write!(dir, "_build/test/lib/dep_a/ebin/dep_a.app", "{application, dep_a, []}.")
    write!(dir, "deps/dep_a/priv/data.txt", "data")
    File.ln_s!("../../../../deps/dep_a/priv", Path.join(build, "lib/dep_a/priv"))
    holder = hold(build)
    on_exit(fn -> send(holder, :release) end)
    {:ok, dir: dir, build: build, holder: holder}
  end

  defp write!(dir, path, body) do
    path = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  # A process of this node holding Mix's build lock on `build` until told.
  defp hold(build) do
    test = self()

    holder =
      spawn(fn ->
        Mix.Sync.Lock.with_lock(build, fn ->
          send(test, :held)

          receive do
            :release -> :ok
          end
        end)
      end)

    assert_receive :held, 10_000
    holder
  end

  @tag scenario: "coding-loop/FR-450/S1"
  test "a declared read-only command beside a held lock starts at once on its own build path, gone after",
       %{dir: dir} do
    started = System.monotonic_time(:millisecond)

    {env, seen} =
      PrivateBuild.run(dir, "openspec_check", ["openspec_check"], fn env ->
        path = :proplists.get_value("MIX_BUILD_PATH", env, nil)

        {env,
         %{
           path: path,
           app: File.read(Path.join(path, "lib/dep_a/ebin/dep_a.app")),
           priv: File.read(Path.join(path, "lib/dep_a/priv/data.txt"))
         }}
      end)

    assert System.monotonic_time(:millisecond) - started < 5_000
    assert [{"MIX_BUILD_PATH", path}] = env
    assert Path.dirname(path) == dir
    refute path == Path.join(dir, "_build/test")
    assert seen.app == {:ok, "{application, dep_a, []}."}
    assert seen.priv == {:ok, "data"}
    refute File.exists?(path)
    assert File.exists?(Path.join(dir, "_build/test/lib/dep_a/ebin/dep_a.app"))
  end

  @tag scenario: "coding-loop/FR-450/S2"
  test "a command not declared read-only keeps _build and waits on its lock",
       %{dir: dir, build: build, holder: holder} do
    test = self()

    env =
      PrivateBuild.run(dir, "precommit", ["openspec_check"], fn env ->
        spawn(fn ->
          Mix.Sync.Lock.with_lock(build, fn -> send(test, :took) end,
            on_taken: fn _pid -> send(test, :waited) end
          )
        end)

        env
      end)

    assert env == []
    assert_receive :waited, 10_000
    refute_received :took
    send(holder, :release)
    assert_receive :took, 10_000
    assert Path.wildcard(Path.join(dir, "_build_*")) == []
  end

  test "a read-only command with the lock free uses _build", %{dir: dir, holder: holder} do
    send(holder, :release)
    ref = Process.monitor(holder)
    assert_receive {:DOWN, ^ref, :process, _, _}, 10_000

    assert PrivateBuild.run(dir, "openspec_check", ["openspec_check"], & &1) == []
  end

  test "a build copied one level deeper holds no dangling priv link once repointed", %{
    dir: dir,
    build: build
  } do
    deeper = Path.join(dir, "deeper/more/test")
    File.mkdir_p!(Path.dirname(deeper))
    {_, 0} = System.cmd("cp", ["-a", build, deeper])

    assert PrivateBuild.dangling(build) == []
    assert PrivateBuild.dangling(deeper) == [Path.join(deeper, "lib/dep_a/priv")]

    assert :ok = PrivateBuild.repoint(build, deeper)
    assert PrivateBuild.dangling(deeper) == []
    assert File.read!(Path.join(deeper, "lib/dep_a/priv/data.txt")) == "data"
  end

  test "a build root seeded at another depth has its dep links repointed, and a dangling one relinked to deps",
       %{dir: dir} do
    root = Path.join(dir, "_build")
    write!(dir, "deps/yamerl/include/yamerl_constr.hrl", "-record(r, {}).")
    write!(dir, "_build/dev/lib/yamerl/ebin/yamerl.app", "{application, yamerl, []}.")
    File.ln_s!("../../../../deps/yamerl/include", Path.join(root, "dev/lib/yamerl/include"))
    seeded = Path.join(dir, "share/lagrange/product-0123456789.build")
    File.mkdir_p!(Path.dirname(seeded))
    {_, 0} = System.cmd("cp", ["-a", root, seeded])
    include = Path.join(seeded, "dev/lib/yamerl/include")

    assert PrivateBuild.dangling(seeded) == [include, Path.join(seeded, "test/lib/dep_a/priv")]

    assert :ok = PrivateBuild.repoint(root, seeded)
    assert PrivateBuild.dangling(seeded) == []
    assert File.read!(Path.join(include, "yamerl_constr.hrl")) == "-record(r, {})."

    File.rm!(include)
    File.ln_s!("../../../../../loops/product/deps/yamerl/include", include)
    File.ln_s!("../../../../gone/priv", Path.join(seeded, "dev/lib/yamerl/priv"))

    assert PrivateBuild.relink(seeded, Path.join(dir, "deps")) ==
             [Path.join(seeded, "dev/lib/yamerl/priv")]

    assert File.read!(Path.join(include, "yamerl_constr.hrl")) == "-record(r, {})."
  end

  test "read_only defaults to none and refuses what is not a list of gate names" do
    assert Lagrange.Loop.Config.validate([])[:read_only] == []

    assert Lagrange.Loop.Config.validate(read_only: ["openspec_check"])[:read_only] == [
             "openspec_check"
           ]

    assert_raise ArgumentError, ~r/read_only/, fn ->
      Lagrange.Loop.Config.validate(read_only: [:x])
    end
  end
end
