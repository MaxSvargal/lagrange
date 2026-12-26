# protects: lagrange-git-maintain repacks each repository of the registry and each mirror, prunes stale worktrees,
# on a host at its usual full load and past a lock a killed run left, and stops while IO pressure full avg60 is over
# its bound or the 15-minute load is over 1.5 times the cores
defmodule LagrangeHost.LoopHostGitMaintainTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-git-maintain")

  @calm "some avg10=1.00 avg60=1.00 avg300=1.00 total=1\nfull avg10=0.00 avg60=2.00 avg300=0.00 total=0\n"
  @busy "some avg10=1.00 avg60=1.00 avg300=1.00 total=1\nfull avg10=0.00 avg60=25.00 avg300=0.00 total=0\n"

  defp git(args, dir \\ ".") do
    {out, 0} =
      System.cmd("git", ["-C", dir | args],
        stderr_to_stdout: true,
        env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_SYSTEM", "/dev/null"}]
      )

    out
  end

  defp setup_repos(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ionice"), "#!/bin/sh\nshift\nexec \"$@\"\n")
    File.chmod!(Path.join(bin, "ionice"), 0o755)

    repo = Path.join(dir, "repo")
    mirrors = Path.join(dir, "srv")
    mirror = Path.join(mirrors, "demo.git")
    File.mkdir_p!(mirrors)
    git(~w(init -q --initial-branch=main #{repo}))
    git(~w(init -q --bare #{mirror}))
    git(~w(-c user.name=t -c user.email=t@t commit -q --allow-empty -m one), repo)
    git(~w(-c user.name=t -c user.email=t@t commit -q --allow-empty -m two), repo)
    git(~w(push -q #{mirror} main), repo)
    git(~w(repack -q -d), repo)
    git(~w(repack -q -d), mirror)
    File.write!(Path.join(dir, "repos"), repo <> "\n")
    %{repo: repo, mirror: mirror, mirrors: mirrors, bin: bin}
  end

  defp run(dir, ctx, pressure, load) do
    File.write!(Path.join(dir, "pressure"), pressure)
    File.write!(Path.join(dir, "loadavg"), load)

    System.cmd(@script, [],
      stderr_to_stdout: true,
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"GIT_MAINTAIN_REPOS", Path.join(dir, "repos")},
        {"GIT_MAINTAIN_MIRRORS", ctx.mirrors},
        {"LAGRANGE_GIT_MAINTAIN_PRESSURE", Path.join(dir, "pressure")},
        {"LAGRANGE_GIT_MAINTAIN_LOADAVG", Path.join(dir, "loadavg")},
        {"LAGRANGE_GIT_MAINTAIN_CORES", "8"}
      ]
    )
  end

  test "a calm host: the repository and the mirror are packed and a stale worktree is pruned",
       %{tmp_dir: dir} do
    ctx = setup_repos(dir)
    stale = Path.join(dir, "wt")
    git(~w(worktree add -q #{stale}), ctx.repo)
    File.rm_rf!(stale)

    {out, 0} = run(dir, ctx, @calm, "0.5 0.5 1.0 1/100 1\n")

    assert out =~ ctx.repo and out =~ ctx.mirror, out
    assert File.exists?(Path.join(ctx.repo, ".git/packed-refs")), out
    assert File.exists?(Path.join(ctx.mirror, "packed-refs")), out
    refute File.exists?(Path.join(ctx.repo, ".git/worktrees/wt")), out
  end

  test "a host at its full load with a lock of a killed run: the lock goes, everything is packed",
       %{tmp_dir: dir} do
    ctx = setup_repos(dir)
    lock = Path.join(ctx.repo, ".git/objects/maintenance.lock")
    File.write!(lock, "")
    File.touch!(lock, System.os_time(:second) - 7 * 3600)
    File.write!(Path.join(ctx.repo, "a"), "loose")
    git(~w(add a), ctx.repo)

    {out, 0} = run(dir, ctx, @calm, "9.0 9.0 8.5 1/100 1\n")

    assert out =~ "removed the stale", out
    refute File.exists?(lock), out
    assert File.exists?(Path.join(ctx.repo, ".git/objects/pack/multi-pack-index")), out
    # The first round packs the object, the second drops its loose copy.
    {out, 0} = run(dir, ctx, @calm, "9.0 9.0 8.5 1/100 1\n")
    assert git(~w(count-objects), ctx.repo) =~ "0 objects", out
  end

  test "the lock of a maintenance that runs stays", %{tmp_dir: dir} do
    ctx = setup_repos(dir)
    lock = Path.join(ctx.repo, ".git/objects/maintenance.lock")
    File.write!(lock, "")

    {out, 0} = run(dir, ctx, @calm, "0.5 0.5 1.0 1/100 1\n")

    assert File.exists?(lock), out
    refute File.exists?(Path.join(ctx.repo, ".git/objects/pack/multi-pack-index")), out
  end

  test "IO pressure over the bound, or load15 over 1.5 times the cores, touches nothing", %{
    tmp_dir: dir
  } do
    ctx = setup_repos(dir)

    {out, 0} = run(dir, ctx, @busy, "0.5 0.5 1.0 1/100 1\n")
    assert out =~ "io pressure 25.00 over the bound 20", out

    {out, 0} = run(dir, ctx, @calm, "13.0 13.0 12.5 1/100 1\n")
    assert out =~ "load15 12.5 over 1.5 times 8 cores", out

    refute File.exists?(Path.join(ctx.repo, ".git/packed-refs"))
    refute File.exists?(Path.join(ctx.mirror, "packed-refs"))
  end
end
