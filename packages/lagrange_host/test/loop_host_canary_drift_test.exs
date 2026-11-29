# protects: each canary run of a Lagrange landing reads the gate stamp of its own host and of each check host and reports DRIFT for a host behind main by a roles or gate-script commit older than 2 h, in its output and its row's note, without changing the row's status; an unreachable host is named unknown (deployment/FR-1604)
defmodule LagrangeHost.LoopHostCanaryDriftTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @helper Path.join(@role, "files/lagrange-canary")
  @verdict Path.join(@role, "files/lagrange-verdict")
  @deployed "packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate"

  # The check host stub: gate@a answers the lane gate's usage with its stamp, any other host is unreachable.
  @ssh ~S"""
  #!/bin/sh
  case " $* " in
    *" gate@a "*)
      echo "lagrange-lane-gate: usage: lagrange-lane-gate REPO ...; scripts of lagrange $STUB_STAMP_A (/usr/local/bin/lagrange-gate.stamp)" >&2
      exit 2
      ;;
  esac
  echo "ssh: connect to host b port 22: Connection refused" >&2
  exit 255
  """

  defp git(args, cd, at \\ nil) do
    date =
      if at,
        do: [{"GIT_COMMITTER_DATE", "@#{at} +0000"}, {"GIT_AUTHOR_DATE", "@#{at} +0000"}],
        else: []

    {out, 0} =
      System.cmd("git", args,
        cd: cd,
        stderr_to_stdout: true,
        env:
          [
            {"GIT_CONFIG_GLOBAL", "/dev/null"},
            {"GIT_CONFIG_SYSTEM", "/dev/null"},
            {"GIT_AUTHOR_NAME", "t"},
            {"GIT_AUTHOR_EMAIL", "t@t"},
            {"GIT_COMMITTER_NAME", "t"},
            {"GIT_COMMITTER_EMAIL", "t@t"}
          ] ++ date
      )

    String.trim(out)
  end

  defp ago(hours), do: System.os_time(:second) - round(hours * 3600)

  # A mirror whose main holds one commit per `{path, hours_ago}`, oldest first; the shas.
  defp landed(dir, commits) do
    mirror = Path.join(dir, "srv/git/lagrange.git")
    work = Path.join(dir, "work")
    File.mkdir_p!(work)
    git(~w(init --bare --initial-branch=main #{mirror}), dir)
    git(~w(init --initial-branch=main #{work}), dir)

    shas =
      for {{path, hours}, i} <- Enum.with_index(commits) do
        file = Path.join(work, path)
        File.mkdir_p!(Path.dirname(file))
        File.write!(file, "#{i}\n")
        git(["add", path], work)
        git(["commit", "-q", "-m", "c#{i}"], work, ago(hours))
        git(~w(rev-parse HEAD), work)
      end

    git(~w(push -q #{mirror} main), work)
    {mirror, shas}
  end

  defp run_canary(dir, mirror, landed, stamp, env \\ []) do
    File.write!(Path.join(mirror, "lagrange-canary-request"), landed <> "\n")
    heavy = Path.join(dir, "heavy")
    File.write!(heavy, "#!/bin/sh\nexit 0\n")
    File.chmod!(heavy, 0o755)
    ssh = Path.join(dir, "ssh")
    File.write!(ssh, @ssh)
    File.chmod!(ssh, 0o755)
    stamp_file = Path.join(dir, "lagrange-gate.stamp")
    if stamp, do: File.write!(stamp_file, "commit #{stamp}\n"), else: File.rm_rf!(stamp_file)

    System.cmd("bash", [@helper, mirror],
      stderr_to_stdout: true,
      env:
        [
          {"HOME", Path.join(dir, "home")},
          {"LAGRANGE_VERDICTS", Path.join(dir, "stream.jsonl")},
          {"LAGRANGE_VERDICT", @verdict},
          {"LAGRANGE_STABLE_TAG", "true"},
          {"LAGRANGE_CANARY_HEAVY", heavy},
          {"LAGRANGE_CANARY_DIR", Path.join(dir, "canary")},
          {"LAGRANGE_CANARY_LOGS", Path.join(dir, "logs")},
          {"LAGRANGE_CANARY_SSH", ssh},
          {"LAGRANGE_GATE_STAMP", stamp_file},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"}
        ] ++ env
    )
  end

  defp row(dir) do
    [row] =
      dir
      |> Path.join("stream.jsonl")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&JSON.decode!/1)
      |> Enum.filter(&(&1["gate"] == "canary" and &1["row"] == "verdict"))

    row
  end

  @tag scenario: "deployment/FR-1604/S1"
  test "a touching commit older than 2 h is drift", %{tmp_dir: dir} do
    {mirror, [stamp, _touch, main]} =
      landed(dir, [{@deployed, 5}, {@deployed, 3}, {"docs/a.md", 1}])

    assert {out, 0} = run_canary(dir, mirror, main, stamp)

    assert out =~
             ~r/canary: DRIFT local stamp #{stamp} main #{main}: 2 behind, 1 touch the roles or gate scripts/,
           out

    row = row(dir)
    assert row["status"] == "ok", inspect(row)
    assert row["note"] =~ "drift:local", inspect(row)
  end

  @tag scenario: "deployment/FR-1604/S2"
  test "no touching commit, or a recent one, is no drift", %{tmp_dir: dir} do
    {mirror, [stamp, _docs, recent, main]} =
      landed(dir, [{@deployed, 5}, {"docs/a.md", 4}, {@deployed, 0.5}, {"docs/b.md", 0.2}])

    assert {out, 0} = run_canary(dir, mirror, recent, stamp)
    refute out =~ "DRIFT", out

    File.rm!(Path.join(dir, "stream.jsonl"))
    assert {out, 0} = run_canary(dir, mirror, main, stamp)
    refute out =~ "DRIFT", out
    assert row(dir)["note"] in [nil, ""], inspect(row(dir))
  end

  @tag scenario: "deployment/FR-1604/S3"
  test "a check host is read through its usage", %{tmp_dir: dir} do
    {mirror, [old, _touch, main]} =
      landed(dir, [{@deployed, 5}, {@deployed, 3}, {"docs/a.md", 1}])

    assert {out, 0} =
             run_canary(dir, mirror, main, main, [
               {"LAGRANGE_CANARY_CHECK_HOSTS", "gate@a gate@b"},
               {"STUB_STAMP_A", old}
             ])

    assert out =~ ~r/canary: DRIFT gate@a stamp #{old} main #{main}: 2 behind, 1 touch/, out
    refute out =~ "DRIFT local", out
    assert out =~ "canary: drift of gate@b unknown: ssh: connect to host b", out
    assert row(dir)["note"] =~ "drift:gate@a", inspect(row(dir))
  end
end
