# protects: lagrange-stable-tag tags the mirror's commit `stable-<today>` only when green names it and the repository's last canary row for it is ok, at most one tag a day and one per commit, and lagrange-canary finishing second cuts it (deployment/FR-487/S1 to S4)
defmodule LagrangeHost.LoopHostStableTagTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @helper Path.join(@role, "files/lagrange-stable-tag")
  @canary Path.join(@role, "files/lagrange-canary")
  @verdict Path.join(@role, "files/lagrange-verdict")

  defp landed(dir, n) do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    git(~w(init --bare --initial-branch=main #{mirror}))
    git(~w(init --initial-branch=main #{work}))

    shas =
      for i <- 1..n do
        File.write!(Path.join(work, "marker"), "c#{i}")
        git(~w(add marker), cd: work)
        git(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-m", "c#{i}"], cd: work)
        String.trim(git(~w(rev-parse HEAD), cd: work))
      end

    git(~w(push #{mirror} main), cd: work)
    {mirror, shas}
  end

  defp env(dir) do
    [
      {"HOME", Path.join(dir, "home")},
      {"LAGRANGE_VERDICTS", Path.join(dir, "stream.jsonl")},
      {"LAGRANGE_VERDICT", @verdict},
      {"LAGRANGE_STABLE_TAG", @helper},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"}
    ]
  end

  defp green(mirror, sha), do: git(~w(--git-dir=#{mirror} update-ref refs/heads/green #{sha}))

  defp canary(dir, sha, status, repo \\ "demo") do
    code = if status == "ok", do: "0", else: "1"
    args = ["end", "canary", sha, "r-#{sha}", code, "repo=#{repo}", "status=#{status}"]
    {_, 0} = System.cmd("bash", [@verdict | args], env: env(dir))
  end

  defp cut(dir, mirror, sha),
    do: System.cmd("bash", [@helper, mirror, sha], env: env(dir), stderr_to_stdout: true)

  defp today, do: "stable-" <> Date.to_iso8601(DateTime.to_date(DateTime.utc_now()))

  defp tags(mirror) do
    case System.cmd("git", ["--git-dir=#{mirror}", "tag", "-l", "stable-*"]) do
      {out, 0} -> String.split(out, "\n", trim: true)
    end
  end

  defp tagged(mirror, tag),
    do: String.trim(git(~w(--git-dir=#{mirror} rev-parse #{tag}^{commit})))

  @tag scenario: "deployment/FR-487/S1"
  test "green and an ok canary row on one commit cut the tag", %{tmp_dir: dir} do
    {mirror, [sha]} = landed(dir, 1)
    green(mirror, sha)
    canary(dir, sha, "ok")

    assert {_, 0} = cut(dir, mirror, sha)

    assert tags(mirror) == [today()]
    assert tagged(mirror, today()) == sha
    note = git(~w(--git-dir=#{mirror} cat-file tag #{today()}))
    assert note =~ "green"
    assert note =~ "canary:#{sha}:r-#{sha}"
  end

  @tag scenario: "deployment/FR-487/S2"
  test "no agreement cuts nothing", %{tmp_dir: dir} do
    {mirror, [a, b]} = landed(dir, 2)

    green(mirror, a)
    canary(dir, b, "ok")
    assert {_, 0} = cut(dir, mirror, b)
    assert tags(mirror) == []

    green(mirror, b)
    canary(dir, b, "warned")
    canary(dir, b, "ok", "other")
    assert {_, 0} = cut(dir, mirror, b)
    assert tags(mirror) == []

    assert {_, 0} = cut(dir, mirror, a)
    assert tags(mirror) == []
  end

  @tag scenario: "deployment/FR-487/S3"
  test "at most one tag a day and one per commit", %{tmp_dir: dir} do
    {mirror, [a, b]} = landed(dir, 2)
    git(~w(--git-dir=#{mirror} tag stable-2026-01-01 #{b}))
    green(mirror, b)
    canary(dir, b, "ok")

    assert {_, 0} = cut(dir, mirror, b)
    assert tags(mirror) == ["stable-2026-01-01"]

    git(~w(--git-dir=#{mirror} tag -d stable-2026-01-01))
    git(~w(--git-dir=#{mirror} tag #{today()} #{a}))
    assert {_, 0} = cut(dir, mirror, b)
    assert tags(mirror) == [today()]
    assert tagged(mirror, today()) == a
  end

  @tag scenario: "deployment/FR-487/S4"
  test "the canary finishing second cuts the tag", %{tmp_dir: dir} do
    {mirror, [sha]} = landed(dir, 1)
    green(mirror, sha)
    File.write!(Path.join(mirror, "lagrange-canary-request"), sha <> "\n")
    heavy = Path.join(dir, "heavy")
    File.write!(heavy, "#!/bin/sh\necho 'canary-failed: '\n")
    File.chmod!(heavy, 0o755)

    canary_env =
      env(dir) ++
        [
          {"LAGRANGE_CANARY_HEAVY", heavy},
          {"LAGRANGE_CANARY_DIR", Path.join(dir, "canary")},
          {"LAGRANGE_CANARY_LOGS", Path.join(dir, "logs")}
        ]

    assert {_, 0} = System.cmd("bash", [@canary, mirror], env: canary_env, stderr_to_stdout: true)
    assert tags(mirror) == [today()]
    assert tagged(mirror, today()) == sha
  end
end
