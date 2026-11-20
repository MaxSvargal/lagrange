defmodule Gatehouse.OpenSpec.LaneNewPruneTest do
  # protects: below the prepush floor `lane.new` removes the worktrees the base holds before it creates the lane, above it removes nothing, and it never refuses the lane for lack of anything to prune (testing/FR-1341)
  # Sync: it sets the disk reading and the shell.
  use ExUnit.Case, async: false

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.Config
  alias Gatehouse.OpenSpec.LaneNew

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub = Path.join(bin, "mix")
    File.write!(stub, "#!/usr/bin/env bash\nexit 0\n")
    File.chmod!(stub, 0o755)

    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.exs", "")
    put(main, "mix.lock", "%{}\n")
    put(main, ".gitignore", "deps/\n_build/\n")
    git_init(main)
    commit(main, "init")

    landed = Path.join(dir, "wt/landed")
    git(main, ["worktree", "add", "-q", "-b", "lane/landed", landed, "main"])
    put(landed, "landed.txt", "x\n")
    commit(landed, "Add landed")
    git(main, ["merge", "-q", "--no-ff", "-m", "land", "lane/landed"])

    Config.put_override(:disk_floor_env, :unset)
    previous = Mix.shell()
    Mix.shell(Mix.Shell.Process)

    on_exit(fn ->
      Config.delete_override(:disk_floor_env)
      Config.delete_override(:disk_free_bytes)
      Mix.shell(previous)
    end)

    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}]
    {:ok, main: main, landed: landed, env: env, wt: Path.join(dir, "wt/new")}
  end

  defp create(ctx), do: LaneNew.create(ctx.main, "new", base: "main", dir: ctx.wt, env: ctx.env)

  @tag scenario: "testing/FR-1341/S1"
  test "below the floor the landed worktree goes before the new lane exists", ctx do
    Config.put_override(:disk_free_bytes, 1 * @gib)

    assert {:ok, path} = create(ctx)

    refute File.exists?(ctx.landed)
    assert File.dir?(path)
    assert_received {:mix_shell, :info, ["freed" <> _]}
  end

  @tag scenario: "testing/FR-1341/S2"
  test "above the floor nothing is pruned", ctx do
    Config.put_override(:disk_free_bytes, 100 * @gib)

    assert {:ok, path} = create(ctx)

    assert File.dir?(ctx.landed)
    assert File.dir?(path)
    refute_received {:mix_shell, :info, _}
  end

  @tag scenario: "testing/FR-1341/S3"
  test "below the floor with nothing to prune the lane is still created", ctx do
    Config.put_override(:disk_free_bytes, 1 * @gib)
    {_, 0} = System.cmd("git", ["worktree", "remove", ctx.landed], cd: ctx.main)

    assert {:ok, path} = create(ctx)

    assert File.dir?(path)
    assert_received {:mix_shell, :info, ["freed 0" <> _]}
  end
end
