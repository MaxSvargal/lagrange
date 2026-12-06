# protects: a forward target's mirror admits only a push whose lagrange-forward option names a host its file lists, refuses any other naming the git primary, and a mirror without the file takes every push (deployment/FR-2043/S1, S2)
defmodule LagrangeHost.LoopHostForwardTargetTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @hook Path.join(
          LagrangeHost.priv(),
          "ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive"
        )
  @primary "dev1@10.0.0.1:/srv/git/lagrange.git"

  defp git(dir, args) do
    System.cmd("git", ["-c", "core.hooksPath=/dev/null" | args],
      cd: dir,
      stderr_to_stdout: true,
      env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}]
    )
  end

  defp git!(dir, args) do
    {out, 0} = git(dir, args)
    String.trim(out)
  end

  defp mirror!(dir, name, target) do
    mirror = Path.join(dir, "#{name}.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(mirror, ["config", "receive.advertisePushOptions", "true"])
    File.cp!(@hook, Path.join(mirror, "hooks/pre-receive"))
    File.chmod!(Path.join(mirror, "hooks/pre-receive"), 0o755)
    if target, do: File.write!(Path.join(mirror, "lagrange-forward-target"), target)
    mirror
  end

  setup %{tmp_dir: dir} do
    work = Path.join(dir, "work")
    git!(dir, ["init", "-q", "-b", "main", work])
    File.write!(Path.join(work, "a.txt"), "a\n")
    git!(work, ["add", "a.txt"])

    git!(work, [
      "-c",
      "user.name=T",
      "-c",
      "user.email=t@example.invalid",
      "commit",
      "-q",
      "-m",
      "Add a"
    ])

    {:ok, work: work}
  end

  defp push(work, mirror, options) do
    {out, status} =
      System.cmd(
        "git",
        ["push", "--porcelain"] ++ Enum.map(options, &"--push-option=#{&1}") ++ [mirror, "main"],
        cd: work,
        stderr_to_stdout: true,
        env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}]
      )

    {out, status}
  end

  defp head(mirror), do: git(mirror, ["rev-parse", "-q", "--verify", "refs/heads/main"])

  @tag scenario: "deployment/FR-2043/S1"
  test "a target admits its listed forwarders and refuses every other push, naming the primary",
       %{tmp_dir: dir, work: work} do
    mirror = mirror!(dir, "target", "primary=#{@primary}\nfrom=dev\nfrom=loop2\n")

    for options <- [[], ["lagrange-forward=intruder"], ["other=dev"]] do
      assert {out, status} = push(work, mirror, options)
      assert status != 0, out
      assert out =~ "forward target" and out =~ @primary, out
      assert {_, 1} = head(mirror)
    end

    assert {out, 0} = push(work, mirror, ["lagrange-forward=loop2"])
    assert {sha, 0} = head(mirror)
    assert String.trim(sha) == git!(work, ["rev-parse", "HEAD"]), out
  end

  @tag scenario: "deployment/FR-2043/S2"
  test "a mirror without the target file takes a push with or without the option",
       %{tmp_dir: dir, work: work} do
    mirror = mirror!(dir, "primary", nil)

    assert {_, 0} = push(work, mirror, [])
    assert {_, 0} = head(mirror)

    File.write!(Path.join(work, "b.txt"), "b\n")
    git!(work, ["add", "b.txt"])

    git!(work, [
      "-c",
      "user.name=T",
      "-c",
      "user.email=t@example.invalid",
      "commit",
      "-q",
      "-m",
      "Add b"
    ])

    assert {_, 0} = push(work, mirror, ["lagrange-forward=dev"])
  end
end
