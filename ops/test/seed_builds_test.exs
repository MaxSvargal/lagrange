defmodule Ops.SeedBuildsTest do
  use ExUnit.Case, async: false

  @moduletag :tmp_dir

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

  @tag scenario: "testing/FR-909/S1"
  test "a linked worktree seeds a missing dependency build from the main checkout" do
    base = Path.join(System.tmp_dir!(), "seed-worktree-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf(base) end)
    main = Path.join(base, "main")
    package(main, "packages/a", [{:jason, "~> 1.0"}])
    package(main, "packages/b", [{:jason, "~> 1.0"}])
    git = &System.cmd("git", &1, cd: main, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-q"])
    {_, 0} = git.(["add", "."])
    {_, 0} = git.(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "x"])
    {_, 0} = git.(["worktree", "add", "-q", Path.join(base, "wt")])
    beam(main, "packages/a", "jason")
    worktree = Path.join(base, "wt")

    assert :ok = Ops.Lanes.seed_builds(worktree, ["packages/b"])

    assert seeded(worktree, "packages/b", "jason") == "packages/a"
  end
end
