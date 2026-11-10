# protects: lagrange-green names the commit it proves and its pid in lagrange-green-proving while the proof runs, and removes it after the verdict (coding-loop/FR-260/S6)
defmodule LagrangeHost.LoopHostGreenProvingTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @green Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-green")

  @helper ~S"""
  #!/bin/sh
  [ "$1" = main ] && exit 0
  cat "$STUB_MIRROR/lagrange-green-proving" >> "$STUB_SEEN"
  [ -e "$STUB_FAIL" ] && { echo "prepush $2 failed with 1; log /x/log"; exit 1; }
  exit 0
  """

  defp git(args, opts \\ []) do
    {out, 0} =
      System.cmd("git", args,
        stderr_to_stdout: true,
        cd: opts[:cd] || ".",
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )

    String.trim(out)
  end

  setup %{tmp_dir: dir} do
    mirror = Path.join(dir, "demo.git")
    work = Path.join(dir, "work")
    git(~w(init -q --bare --initial-branch=main #{mirror}))
    git(~w(init -q --initial-branch=main #{work}))
    File.write!(Path.join(work, "f"), "1\n")
    git(~w(add f), cd: work)
    git(~w(commit -qm c1), cd: work)
    git(~w(push -q #{mirror} main), cd: work)
    helper = Path.join(dir, "helper")
    File.write!(helper, @helper)
    File.chmod!(helper, 0o755)
    %{mirror: mirror, helper: helper, sha: git(~w(rev-parse HEAD), cd: work)}
  end

  defp prove(%{tmp_dir: dir, mirror: mirror, helper: helper, sha: sha}) do
    System.cmd(@green, [mirror, sha, helper],
      stderr_to_stdout: true,
      env: [
        {"STUB_MIRROR", mirror},
        {"STUB_SEEN", Path.join(dir, "seen")},
        {"STUB_FAIL", Path.join(dir, "fail")}
      ]
    )
  end

  defp proving(mirror), do: Path.join(mirror, "lagrange-green-proving")

  @tag scenario: "coding-loop/FR-260/S6"
  test "a passing proof names its commit and pid while it runs and removes the record after",
       %{tmp_dir: dir, mirror: mirror, sha: sha} = ctx do
    assert {_, 0} = prove(ctx)

    assert [^sha, pid] =
             dir |> Path.join("seen") |> File.read!() |> String.trim() |> String.split("\t")

    assert {_, ""} = Integer.parse(pid)
    refute File.exists?(proving(mirror))
    assert git(~w(--git-dir #{mirror} rev-parse refs/heads/green)) == sha
  end

  @tag scenario: "coding-loop/FR-260/S6"
  test "a failed proof removes the record after writing its marker",
       %{tmp_dir: dir, mirror: mirror, sha: sha} = ctx do
    File.write!(Path.join(dir, "fail"), "")

    assert {_, 1} = prove(ctx)

    assert File.read!(Path.join(dir, "seen")) =~ sha
    assert File.read!(Path.join(mirror, "lagrange-green-failed")) == "#{sha}\t/x/log\n"
    refute File.exists?(proving(mirror))
  end
end
