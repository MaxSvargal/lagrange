defmodule Ops.SeedBuildsTest do
  @moduledoc """
  The lane preparation seeds a package's test builds (`testing/FR-909`) and
  brings a linked worktree's `deps/` to its `mix.lock` once per lock
  (`testing/FR-1045`).
  """
  # Sync: seeding reads the node's cwd, Mix project and env, which the watcher below samples.
  use ExUnit.Case, async: false

  # protects: testing/FR-909, testing/FR-1045

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root_lock Path.expand("../../mix.lock", __DIR__)
  @root_deps Path.expand("../../deps", __DIR__)

  defp package(root, package, deps) do
    dir = Path.join(root, package)
    File.mkdir_p!(dir)
    module = "Seed#{System.unique_integer([:positive])}.MixProject"

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule #{module} do
      use Mix.Project
      def project, do: [app: :#{Path.basename(package)}, version: "0.1.0", deps: #{inspect(deps)}]
    end
    """)
  end

  defp beam(root, package, dep) do
    ebin = Path.join([root, package, "_build/test/lib", dep, "ebin"])
    File.mkdir_p!(ebin)
    File.write!(Path.join(ebin, "#{dep}.beam"), "built in #{package}")
    File.write!(Path.join(ebin, "#{dep}.app"), "")
  end

  defp seeded(root, package, dep) do
    case File.read(Path.join([root, package, "_build/test/lib", dep, "ebin/#{dep}.beam"])) do
      {:ok, "built in " <> source} -> source
      {:error, _} -> nil
    end
  end

  @tag subject: "testing/FR-934/S1"
  test "a build another step is still compiling is no source", %{tmp_dir: root} do
    package(root, "packages/a", [{:jason, "~> 1.0"}])
    package(root, "packages/b", [{:jason, "~> 1.0"}])
    beam(root, "packages/a", "jason")
    File.rm!(Path.join(root, "packages/a/_build/test/lib/jason/ebin/jason.app"))

    assert :ok = Ops.Lanes.seed_builds(root, ["packages/a", "packages/b"])

    assert seeded(root, "packages/b", "jason") == nil
  end

  @tag subject: "testing/FR-934/S2"
  test "a copy that fails leaves the package to compile its own", %{tmp_dir: root} do
    package(root, "packages/a", [{:jason, "~> 1.0"}])
    package(root, "packages/b", [{:jason, "~> 1.0"}])
    beam(root, "packages/a", "jason")
    unreadable = Path.join(root, "packages/a/_build/test/lib/jason/ebin/jason.beam")
    File.chmod!(unreadable, 0o000)
    on_exit(fn -> File.chmod(unreadable, 0o644) end)

    assert :ok = Ops.Lanes.seed_builds(root, ["packages/a", "packages/b"])

    build = Path.join(root, "packages/b/_build/test")
    assert File.ls!(Path.join(build, "lib")) == []
    assert File.ls!(build) == ["lib"]
  end

  @tag scenario: "testing/FR-934/S3"
  test "two steps that seed one package at once both return, and it holds the dependency whole",
       %{tmp_dir: root} do
    package(root, "packages/a", [{:jason, "~> 1.0"}])
    package(root, "packages/b", [{:jason, "~> 1.0"}])
    beam(root, "packages/a", "jason")
    ebin = Path.join(root, "packages/a/_build/test/lib/jason/ebin")
    for n <- 1..400, do: File.write!(Path.join(ebin, "m#{n}.beam"), "")

    seeders =
      for _ <- 1..4,
          do: Task.async(fn -> Ops.Lanes.seed_builds(root, ["packages/a", "packages/b"]) end)

    assert Enum.map(seeders, &Task.await(&1, 60_000)) == [:ok, :ok, :ok, :ok]
    assert seeded(root, "packages/b", "jason") == "packages/a"
    assert length(File.ls!(Path.join(root, "packages/b/_build/test/lib/jason/ebin"))) == 402
    assert File.ls!(Path.join(root, "packages/b/_build/test")) == ["lib"]
  end

  test "a package compiles a shared Hex dependency once, never one it configures or a path one",
       %{tmp_dir: root} do
    package(root, "packages/a", [{:jason, "~> 1.0"}, {:lagrange_kernel, path: "../k"}])
    package(root, "packages/b", [{:jason, "~> 1.0"}, {:lagrange_kernel, path: "../k"}])
    package(root, "packages/c", [{:jason, "~> 1.0"}])
    package(root, "packages/d", [])
    beam(root, "packages/a", "jason")
    beam(root, "packages/a", "lagrange_kernel")

    File.mkdir_p!(Path.join(root, "packages/c/config"))

    File.write!(
      Path.join(root, "packages/c/config/config.exs"),
      "import Config\nconfig :jason, x: 1\n"
    )

    dirs = ["packages/a", "packages/b", "packages/c", "packages/d"]
    assert :ok = Ops.Lanes.seed_builds(root, dirs)

    assert seeded(root, "packages/b", "jason") == "packages/a"
    refute seeded(root, "packages/c", "jason")
    refute seeded(root, "packages/b", "lagrange_kernel")
    refute seeded(root, "packages/d", "jason")
  end

  # A path dependency's optional modules follow the package that built it, as
  # `Mix.Tasks.Gatehouse.Install` does with Igniter, and its source moves under the clone.
  test "a path dependency is never seeded, whatever its name", %{tmp_dir: root} do
    package(root, "packages/a", [{:gatehouse, path: "../gatehouse"}, {:igniter, "~> 0.6"}])
    package(root, "packages/b", [{:gatehouse, path: "../gatehouse"}])
    package(root, "packages/gatehouse", [])
    beam(root, "packages/a", "gatehouse")

    assert :ok = Ops.Lanes.seed_builds(root, ["packages/a", "packages/b"])

    refute seeded(root, "packages/b", "gatehouse")
  end

  test "seeding leaves the node's cwd, Mix project and env to the steps running beside it",
       %{tmp_dir: root} do
    dirs = for n <- 1..6, do: "packages/p#{n}"
    for dir <- dirs, do: package(root, dir, [{:jason, "~> 1.0"}, {:k, path: "../p1"}])
    watcher = Task.async(fn -> observe(MapSet.new()) end)

    assert :ok = Ops.Lanes.seed_builds(root, dirs)

    send(watcher.pid, :stop)
    assert [{File.cwd!(), Mix.Project.get(), Mix.env()}] == MapSet.to_list(Task.await(watcher))
  end

  defp observe(seen) do
    seen = MapSet.put(seen, {File.cwd!(), Mix.Project.get(), Mix.env()})

    receive do
      :stop -> seen
    after
      0 -> observe(seen)
    end
  end

  test "a dependency is seeded only from a build that saw the same optional dependencies",
       %{tmp_dir: root} do
    File.write!(Path.join(root, "mix.lock"), """
    %{
      "crux": {:hex, :crux, "0.1.5", "h", [:mix], [{:picosat_elixir, "~> 0.2", [hex: :picosat_elixir, repo: "hexpm", optional: true]}], "hexpm", "h"},
      "picosat_elixir": {:hex, :picosat_elixir, "0.2.3", "h", [:make, :mix], [], "hexpm", "h"}
    }
    """)

    package(root, "packages/bare", [{:crux, "~> 0.1"}])
    package(root, "packages/solver", [{:crux, "~> 0.1"}, {:picosat_elixir, "~> 0.2"}])
    package(root, "packages/target", [{:crux, "~> 0.1"}, {:picosat_elixir, "~> 0.2"}])
    package(root, "packages/plain", [{:crux, "~> 0.1"}])
    beam(root, "packages/bare", "crux")

    dirs = ["packages/bare", "packages/solver", "packages/target", "packages/plain"]
    assert :ok = Ops.Lanes.seed_builds(root, dirs)

    refute seeded(root, "packages/target", "crux")
    assert seeded(root, "packages/plain", "crux") == "packages/bare"

    beam(root, "packages/solver", "crux")
    assert :ok = Ops.Lanes.seed_builds(root, dirs)

    assert seeded(root, "packages/target", "crux") == "packages/solver"
  end

  test "a build compiled before an optional dependency joined is no source and is compiled again",
       %{tmp_dir: root} do
    File.write!(Path.join(root, "mix.lock"), """
    %{
      "crux": {:hex, :crux, "0.1.5", "h", [:mix], [{:picosat_elixir, "~> 0.2", [hex: :picosat_elixir, repo: "hexpm", optional: true]}], "hexpm", "h"},
      "picosat_elixir": {:hex, :picosat_elixir, "0.2.3", "h", [:make, :mix], [], "hexpm", "h"}
    }
    """)

    package(root, "packages/stale", [{:crux, "~> 0.1"}, {:picosat_elixir, "~> 0.2"}])
    package(root, "packages/target", [{:crux, "~> 0.1"}, {:picosat_elixir, "~> 0.2"}])
    package(root, "packages/plain", [{:crux, "~> 0.1"}])
    beam(root, "packages/stale", "crux")
    manifest(root, "packages/stale", "crux", [])
    beam(root, "packages/plain", "crux")
    manifest(root, "packages/plain", "crux", [:picosat_elixir])

    dirs = ["packages/stale", "packages/target", "packages/plain"]
    assert :ok = Ops.Lanes.seed_builds(root, dirs)

    refute seeded(root, "packages/target", "crux")
    refute seeded(root, "packages/stale", "crux")
    assert seeded(root, "packages/plain", "crux") == "packages/plain"
  end

  # The tuple shape of Mix's elixir manifest, holding the lock a build compiled with.
  defp manifest(root, package, dep, beside) do
    dir = Path.join([root, package, "_build/test/lib", dep, ".mix"])
    File.mkdir_p!(dir)
    lock = for app <- beside, do: {app, {:hex, app, "0.0.0"}}
    manifest = {35, %{}, %{}, %{}, [], [], "deps/#{dep}", %{local: [], lock: lock}, 0, 0}
    File.write!(Path.join(dir, "compile.elixir"), :erlang.term_to_binary(manifest))
  end

  @tag scenario: "testing/FR-909/S1"
  test "a linked worktree seeds a missing dependency build from the main checkout" do
    base = Path.join(System.tmp_dir!(), "seed-worktree-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf(base) end)
    main = Path.join(base, "main")
    package(main, "packages/a", [{:jason, "~> 1.0"}])
    package(main, "packages/b", [{:jason, "~> 1.0"}])
    git = &System.cmd("git", &1, cd: main, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-b", "main", "-q"])
    {_, 0} = git.(["add", "."])
    {_, 0} = git.(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "x"])
    {_, 0} = git.(["worktree", "add", "-q", Path.join(base, "wt")])
    beam(main, "packages/a", "jason")
    worktree = Path.join(base, "wt")

    assert :ok = Ops.Lanes.seed_builds(worktree, ["packages/b"])

    assert seeded(worktree, "packages/b", "jason") == "packages/a"
  end

  @lock """
  %{
    "ash": {:hex, :ash, "3.5.0", "h", [:mix], [], "hexpm", "h"},
    "jason": {:hex, :jason, "1.4.4", "h", [:mix], [], "hexpm", "h"},
    "oban": {:hex, :oban, "2.20.1", "h", [:mix], [], "hexpm", "h"},
  }
  """

  # Fetches each locked dependency whose `deps/<dep>/VERSION` differs from the
  # lock, as `mix deps.get` does, and logs each command and fetch.
  defp mix_stub(root) do
    stub = Path.join(root, "mix")
    log = Path.join(root, "mix.log")

    File.write!(stub, """
    #!/usr/bin/env bash
    echo "$(basename "$PWD") ${MIX_ENV:-none} $*" >> "#{log}"
    [ "$1" = deps.get ] || exit 0
    [ -n "${STUB_FAIL:-}" ] && { echo "** (Mix) the dependency elixir_make is not available"; exit 1; }
    sed -nE 's/^ *"([a-z_]+)": \\{:hex, :[a-z_]+, "([^"]+)".*/\\1 \\2/p' mix.lock |
      while read -r dep version; do
        if [ "$(cat "deps/$dep/VERSION" 2>/dev/null)" != "$version" ]; then
          mkdir -p "deps/$dep" && echo "$version" > "deps/$dep/VERSION"
          echo "fetched $dep" >> "#{log}"
        fi
      done
    """)

    File.chmod!(stub, 0o755)
    {stub, log}
  end

  defp versions!(checkout, versions) do
    for {dep, version} <- versions do
      File.mkdir_p!(Path.join([checkout, "deps", dep]))
      File.write!(Path.join([checkout, "deps", dep, "VERSION"]), version <> "\n")
    end
  end

  defp version(checkout, dep) do
    case File.read(Path.join([checkout, "deps", dep, "VERSION"])) do
      {:ok, version} -> String.trim(version)
      {:error, _} -> nil
    end
  end

  defp linked_worktree(root, lock) do
    main = Path.join(root, "main")
    File.mkdir_p!(main)
    File.write!(Path.join(main, "mix.lock"), lock)
    File.write!(Path.join(main, ".gitignore"), "deps/\n_build/\n")
    git = &System.cmd("git", &1, cd: main, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-b", "main", "-q"])
    {_, 0} = git.(["add", "."])
    {_, 0} = git.(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "x"])
    {_, 0} = git.(["worktree", "add", "-q", Path.join(root, "wt")])
    {main, Path.join(root, "wt")}
  end

  defp stamp(checkout) do
    hash = :crypto.hash(:sha256, File.read!(Path.join(checkout, "mix.lock")))
    Base.encode16(hash, case: :lower) <> " test deps.get\n"
  end

  @tag scenario: "testing/FR-1045/S2"
  test "a worktree's deps reach its lock: the missing ones cloned, the stale ones fetched, its own kept",
       %{tmp_dir: root} do
    {main, wt} = linked_worktree(root, @lock)
    {mix, log} = mix_stub(root)
    versions!(main, %{"ash" => "3.4.0", "jason" => "1.4.4", "oban" => "2.19.0"})
    versions!(wt, %{"ash" => "3.5.0", "oban" => "2.19.0"})

    assert :ok = Ops.Lanes.prepare_deps(wt, mix)

    assert {version(wt, "ash"), version(wt, "jason"), version(wt, "oban")} ==
             {"3.5.0", "1.4.4", "2.20.1"}

    assert File.read!(log) == "wt test deps.get\nfetched oban\n"
    assert File.read!(Path.join(wt, "_build/gatehouse_prepared")) == stamp(wt)
    assert version(main, "oban") == "2.19.0"
  end

  @tag scenario: "testing/FR-1045/S3"
  test "a worktree whose stamp holds its lock's hash fetches nothing", %{tmp_dir: root} do
    {_main, wt} = linked_worktree(root, @lock)
    {mix, log} = mix_stub(root)
    versions!(wt, %{"ash" => "3.5.0"})
    File.mkdir_p!(Path.join(wt, "_build"))
    File.write!(Path.join(wt, "_build/gatehouse_prepared"), stamp(wt))

    assert :ok = Ops.Lanes.prepare_deps(wt, mix)

    refute File.exists?(log)
  end

  @tag subject: "testing/FR-1045/linked-deps"
  test "a worktree whose deps links to the main checkout's fetches into a clone of its own",
       %{tmp_dir: root} do
    {main, wt} = linked_worktree(root, @lock)
    {mix, _log} = mix_stub(root)
    versions!(main, %{"ash" => "3.5.0", "jason" => "1.4.4", "oban" => "2.19.0"})
    File.ln_s!(Path.join(main, "deps"), Path.join(wt, "deps"))
    File.mkdir_p!(Path.join(wt, "_build"))
    File.write!(Path.join(wt, "_build/gatehouse_prepared"), stamp(wt))

    assert :ok = Ops.Lanes.prepare_deps(wt, mix)

    assert {:ok, %File.Stat{type: :directory}} = File.lstat(Path.join(wt, "deps"))
    assert {version(wt, "jason"), version(wt, "oban")} == {"1.4.4", "2.20.1"}
    assert version(main, "oban") == "2.19.0"
  end

  @tag subject: "testing/FR-1045/failed-fetch"
  test "a failed deps.get fails the lane naming the worktree and the dependency, and leaves no stamp",
       %{tmp_dir: root} do
    {_main, wt} = linked_worktree(root, @lock)
    {mix, _log} = mix_stub(root)

    error =
      assert_raise Mix.Error, fn ->
        Ops.Lanes.prepare_deps(wt, mix, [{"STUB_FAIL", "1"}])
      end

    assert error.message =~ wt
    assert error.message =~ "the dependency elixir_make is not available"
    refute File.exists?(Path.join(wt, "_build/gatehouse_prepared"))
  end

  @tag scenario: "testing/FR-1045/S1"
  test "a real offline deps.get brings a fresh worktree's deps to a lock naming elixir_make",
       %{tmp_dir: root} do
    [entry] =
      @root_lock
      |> File.read!()
      |> String.split("\n")
      |> Enum.filter(&String.starts_with?(&1, ~s(  "elixir_make":)))

    {main, wt} = linked_worktree(root, "%{\n" <> entry <> "\n}\n")
    [_, version] = Regex.run(~r/:elixir_make, "([^"]+)"/, entry)

    for checkout <- [main, wt] do
      File.write!(Path.join(checkout, "mix.exs"), """
      defmodule FreshWorktree.MixProject do
        use Mix.Project
        def project, do: [app: :fresh_worktree, version: "0.1.0", deps: [{:elixir_make, "#{version}"}]]
      end
      """)
    end

    File.mkdir_p!(Path.join(main, "deps"))

    {_, 0} =
      System.cmd("cp", ["-R", Path.join(@root_deps, "elixir_make"), Path.join(main, "deps/")])

    assert :ok = Ops.Lanes.prepare_deps(wt, "mix", [{"HEX_OFFLINE", "1"}])

    assert File.regular?(Path.join(wt, "deps/elixir_make/mix.exs"))
    assert File.read!(Path.join(wt, "_build/gatehouse_prepared")) == stamp(wt)
  end

  @tag subject: "testing/FR-1069"
  test "a stamp the session hook wrote for the lock fetches nothing", %{tmp_dir: root} do
    {_main, wt} = linked_worktree(root, @lock)
    {mix, log} = mix_stub(root)
    versions!(wt, %{"ash" => "3.5.0"})
    File.mkdir_p!(Path.join(wt, "_build"))

    File.write!(
      Path.join(wt, "_build/gatehouse_prepared"),
      String.replace(stamp(wt), " deps.get\n", " deps.get,compile,gatehouse.githooks\n")
    )

    assert :ok = Ops.Lanes.prepare_deps(wt, mix)

    refute File.exists?(log)
  end

  @tag subject: "testing/FR-1069"
  test "a stamp in the old two-field form fetches again", %{tmp_dir: root} do
    {_main, wt} = linked_worktree(root, @lock)
    {mix, log} = mix_stub(root)
    versions!(wt, %{"ash" => "3.5.0"})
    File.mkdir_p!(Path.join(wt, "_build"))

    File.write!(
      Path.join(wt, "_build/gatehouse_prepared"),
      String.replace(stamp(wt), " deps.get", "")
    )

    assert :ok = Ops.Lanes.prepare_deps(wt, mix)

    assert File.read!(log) =~ "wt test deps.get\n"
    assert File.read!(Path.join(wt, "_build/gatehouse_prepared")) == stamp(wt)
  end
end
