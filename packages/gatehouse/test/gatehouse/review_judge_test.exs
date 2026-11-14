defmodule Gatehouse.ReviewJudgeTest do
  @moduledoc "`verification/FR-910`: an outside judge can only comment."
  use ExUnit.Case, async: true

  alias Gatehouse.Review

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git!(dir, args) do
    {_, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: dir,
        stderr_to_stdout: true
      )
  end

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "lib"))
    git!(dir, ["init", "-q", "-b", "main"])
    File.write!(Path.join(dir, "lib/a.ex"), "defmodule A do\n  def go, do: 1\nend\n")
    File.write!(Path.join(dir, "lib/other.ex"), "defmodule Other do\nend\n")
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", "base"])
    File.write!(Path.join(dir, "lib/a.ex"), "defmodule A do\n  def go, do: 2\nend\n")
    %{dir: dir}
  end

  defp judge(dir, script, env \\ []) do
    path = Path.join(dir, "judge.sh")
    File.write!(path, "#!/bin/sh\n" <> script)
    File.chmod!(path, 0o755)

    Review.run(dir,
      base: "main",
      settings: [sources: [], judge: {"sh " <> path, env: env}, mutant_budget: 1000, yield: nil]
    )
  end

  defp finding(file, line),
    do:
      ~s({"rule": "judge.logic", "file": "#{file}", "line": #{line}, "claim": "returns 2", "failure": "callers expect 1"})

  @tag scenario: "verification/FR-910/S1"
  test "a finding citing a file outside the diff is dropped and counted", %{dir: dir} do
    report =
      judge(dir, """
      cat > /dev/null
      echo '{"findings": [#{finding("lib/a.ex", 2)}, #{finding("lib/other.ex", 1)}, #{finding("lib/a.ex", 3)}]}'
      """)

    assert report.sources == [judge: :ran]
    assert [%{source: :judge, file: "lib/a.ex", line: 2}] = report.findings
    assert report.dropped == 2
    assert Review.markdown(report) =~ "Dropped: 2 judge finding(s)"
  end

  @tag scenario: "verification/FR-910/S2"
  test "a judge that exits non-zero or prints other output is listed as not run",
       %{dir: dir} do
    assert %{sources: [judge: {:not_run, "the judge exited 3"}], findings: []} =
             judge(dir, "exit 3\n")

    assert %{sources: [judge: {:not_run, reason}], findings: []} =
             judge(dir, "echo 'looks fine to me'\n")

    assert reason =~ "no JSON object"

    assert %{sources: [judge: {:not_run, "the judge returned an invalid finding" <> _}]} =
             judge(dir, ~s(echo '{"findings": [{"file": "lib/a.ex", "line": 0}]}'\n))
  end

  @tag scenario: "verification/FR-910/S3"
  test "the judge sees only PATH and its allowlisted variables", %{dir: dir} do
    System.put_env("GATEHOUSE_JUDGE_SECRET", "s3cret")
    System.put_env("GATEHOUSE_JUDGE_ALLOWED", "yes")

    on_exit(fn ->
      System.delete_env("GATEHOUSE_JUDGE_SECRET")
      System.delete_env("GATEHOUSE_JUDGE_ALLOWED")
    end)

    out = Path.join(dir, "env.txt")

    report =
      judge(
        dir,
        """
        env > #{out}
        grep -q '"diff":' && echo '{"findings": []}'
        """,
        ["GATEHOUSE_JUDGE_ALLOWED"]
      )

    assert report.sources == [judge: :ran]
    seen = File.read!(out)
    assert seen =~ "GATEHOUSE_JUDGE_ALLOWED=yes"
    refute seen =~ "GATEHOUSE_JUDGE_SECRET"
    refute seen =~ "HOME="
  end
end
