defmodule Ops.SeedBuildsTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  defp beam(root, package, dep) do
    ebin = Path.join([root, package, "_build/test/lib", dep, "ebin"])
    File.mkdir_p!(ebin)
    File.write!(Path.join(ebin, "#{dep}.beam"), "built")
  end

  defp seeded?(root, package, dep),
    do: File.regular?(Path.join([root, package, "_build/test/lib", dep, "ebin/#{dep}.beam"]))

  test "a package compiles a shared Hex dependency once, never one it configures or a path one",
       %{tmp_dir: root} do
    beam(root, "packages/a", "jason")
    beam(root, "packages/a", "lagrange_kernel")
    File.mkdir_p!(Path.join(root, "packages/b"))
    File.mkdir_p!(Path.join(root, "packages/c/config"))

    File.write!(
      Path.join(root, "packages/c/config/config.exs"),
      "import Config\nconfig :jason, x: 1\n"
    )

    assert :ok = Ops.Lanes.seed_builds(root, ["packages/a", "packages/b", "packages/c"])

    assert seeded?(root, "packages/b", "jason")
    refute seeded?(root, "packages/c", "jason")
    refute seeded?(root, "packages/b", "lagrange_kernel")
  end

  @tag scenario: "testing/FR-909/S1"
  test "a linked worktree seeds a missing dependency build from the main checkout" do
    base = Path.join(System.tmp_dir!(), "seed-worktree-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf(base) end)
    main = Path.join(base, "main")
    File.mkdir_p!(Path.join(main, "packages/b"))
    File.write!(Path.join(main, "packages/b/mix.exs"), "")
    git = &System.cmd("git", &1, cd: main, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-q"])
    {_, 0} = git.(["add", "."])
    {_, 0} = git.(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "x"])
    {_, 0} = git.(["worktree", "add", "-q", Path.join(base, "wt")])
    beam(main, "packages/a", "jason")
    worktree = Path.join(base, "wt")

    assert :ok = Ops.Lanes.seed_builds(worktree, ["packages/b"])

    assert seeded?(worktree, "packages/b", "jason")
  end
end
