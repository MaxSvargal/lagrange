# protects: deployment/FR-9355 a mirror's pre-receive hook refuses a push of main whose changed `.gatehouse.exs` the loop checkout's code does not load, with the refusal's message, and admits other refs, unchanged settings and a check that cannot run
defmodule LagrangeHost.LoopHostSettingsHookTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @hook Path.join(
          LagrangeHost.priv(),
          "ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive"
        )

  defp git(dir, args), do: System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp git!(dir, args) do
    {out, 0} = git(dir, args)
    String.trim(out)
  end

  defp commit!(dir, file, body) do
    File.write!(Path.join(dir, file), body)
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", "Set #{file}"])
    git!(dir, ["rev-parse", "HEAD"])
  end

  defp check_file!(mirror, lib),
    do:
      File.write!(
        Path.join(mirror, "lagrange-settings-check"),
        "lib=#{lib}\nref=refs/heads/main\n"
      )

  setup %{tmp_dir: dir} do
    mirror = Path.join(dir, "mirror.git")
    work = Path.join(dir, "work")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    File.cp!(@hook, Path.join(mirror, "hooks/pre-receive"))
    File.chmod!(Path.join(mirror, "hooks/pre-receive"), 0o755)
    check_file!(mirror, Path.join(Mix.Project.build_path(), "lib"))

    git!(dir, ["init", "-q", "-b", "main", work])
    git!(work, ["config", "user.email", "t@example.invalid"])
    git!(work, ["config", "user.name", "T"])
    git!(work, ["remote", "add", "origin", mirror])
    commit!(work, ".gatehouse.exs", "[]\n")
    git!(work, ["push", "-q", "origin", "main"])
    {:ok, mirror: mirror, work: work}
  end

  @tag scenario: "deployment/FR-9355/S1"
  test "a push of main with settings the code refuses is refused with the refusal", ctx do
    sha = commit!(ctx.work, ".gatehouse.exs", "[no_such_setting: true]\n")

    assert {out, status} = git(ctx.work, ["push", "origin", "main"])
    assert status != 0
    assert out =~ "lagrange-settings: commit #{sha} (refs/heads/main)"
    assert out =~ "no_such_setting"
    refute git!(ctx.mirror, ["rev-parse", "main"]) == sha
  end

  @tag scenario: "deployment/FR-9355/S2"
  test "a branch, unchanged settings and a check that cannot run are admitted", ctx do
    commit!(ctx.work, "a.txt", "a")
    assert {_, 0} = git(ctx.work, ["push", "-q", "origin", "main"])

    sha = commit!(ctx.work, ".gatehouse.exs", "[no_such_setting: true]\n")
    assert {_, 0} = git(ctx.work, ["push", "-q", "origin", "HEAD:refs/heads/lane/x"])

    check_file!(ctx.mirror, Path.join(ctx.tmp_dir, "no-build"))
    assert {out, 0} = git(ctx.work, ["push", "origin", "main"])
    assert out =~ "lagrange-settings: warning: admitted unchecked"
    assert git!(ctx.mirror, ["rev-parse", "main"]) == sha
  end
end
